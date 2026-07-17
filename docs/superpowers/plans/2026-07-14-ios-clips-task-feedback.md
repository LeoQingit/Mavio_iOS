# iOS Clips Task Queue, Feedback, and Pause Asset Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Clips' blocking HUD/system-Alert operation flow with one process-local FIFO download/stitch/delete queue, approved task-card/toast feedback, precise stop/leave behavior, and the supplied shared pause asset.

**Architecture:** Keep clip selection/playback in `ClipsFeatureModel`, but move immutable operation batches and serial execution into `ClipTaskQueue` with an injected executor. Keep task-card/toast timing in a separate `ClipsTaskFeedbackPresenter` so queue correctness and UI timing are independently deterministic, while rendering through the existing shared `MavioToastView`/`MavioToastOverlay`. Compose feedback between Clips content and full-screen playback, with confirmation modals above all of them.

**Tech Stack:** Swift 6, SwiftUI, Observation, AVFoundation, Photos, Swift concurrency, XCTest, existing `MavioVideoClipper`, iOS 17+.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens` on `codex/ui-design-tokens`; preserve unrelated dirty changes.
- Use `docs/superpowers/specs/2026-07-14-ios-photo-picker-analysis-scheduling-feedback-design.md`, `docs/superpowers/specs/2026-07-17-ios-toast-clips-reconciliation-design.md`, and existing approved Clips/Summary specs as authority. The reconciliation spec wins for every Toast visual, placement, and ownership conflict.
- Do not change normal Clips, Summary, player, list, speed-menu, or delete-confirmation geometry except feedback layering and operation enablement.
- Download, stitch, and delete share one process-local FIFO queue; only one batch executes.
- All selection and operation controls stay enabled during work. Every click snapshots operation plus ordered IDs; exact duplicate operation/ID batches are suppressed.
- Revalidate before execution, prune missing IDs, skip empty batches and stitch batches with fewer than two IDs, and process in current All clips order.
- Batch operations continue after individual failure. Report once at batch end; retry only failed IDs and preserve successful effects.
- Active/failed card uses approved Lanhu indices 37/33; stop confirmation index31; success toast index75.
- Card opacity is 0.20s easeInOut; internal content/progress is 0.10s easeInOut; minimum visible time is 0.6s.
- Toast opacity is 0.20s easeInOut, visible for 2s after fade-in, then has a 0.2s drop cooldown. Drop arrivals while visible, cooling down, or keyboard-visible.
- Clips must reuse `MavioToastView`, `MavioToastOverlay`, `MavioToastStyle`, `MavioToastLayout`, and `MavioToastMotion`; do not create a Clips-specific Toast renderer or duplicate Toast layout constants.
- Without a task card, Toast bottom is exactly 34pt above the physical screen bottom and ignores safe areas. With any visible task card, success and warning Toasts sit exactly 8pt above the card.
- Entering Clips clears any parent Recording Toast. Leaving Clips clears Clips feedback and never restores that Recording Toast.
- Leaving Clips clears feedback. Full-screen playback and delete confirmation do not count as leaving Clips.
- Layering is `Clips content < task card/toast < full-screen player < confirmation modal`.
- Stopping is silent. X stops current batch only; leaving Stop cancels current and all queued batches.
- Replace `pause.fill` only through shared `ClipVideoControls`; retain 14pt visual, 22pt hit target, alignment, and behavior.
- Before every commit, inspect `git diff --cached`; stage only this plan's hunks and never absorb unrelated pre-existing worktree changes.

---

## File Map

**Create**

- `Mavio/Features/Clips/ClipTaskQueue.swift`: immutable batches, dedupe/revalidation, serial execution, failure pause/retry, stop semantics.
- `Mavio/Features/Clips/ClipTaskExecutor.swift`: adapter over export/Photos/coordinator delete with truthful progress.
- `Mavio/Features/Clips/ClipsTaskFeedbackPresenter.swift`: card/toast transitions, timing, event-drop windows, keyboard/page lifecycle.
- `Mavio/Features/Clips/ClipsTaskCardView.swift`: active/failed card.
- `Mavio/Features/Clips/ClipStopConfirmationView.swift`: stop-current and leave-stop-all confirmation.
- `MavioTests/ClipTaskQueueTests.swift`, `ClipTaskExecutorTests.swift`, `ClipsTaskFeedbackPresenterTests.swift`, `ClipStopConfirmationTests.swift`.

**Modify**

- `Mavio/Features/Clips/ClipsFeatureModel.swift`: enqueue snapshots, remove locking/HUD/operation Alerts, synchronize deletion/player/list after queue events.
- `Mavio/Features/Clips/ClipsView.swift`: feedback layers, stop/leave interception, keyboard state, and removal of blocking HUD.
- `Mavio/Features/Clips/ClipsPlayerViews.swift`: controls remain enabled and local pause asset.
- `Mavio/Features/Clips/ClipExportService.swift`: Photos permission and progress-capable export adapter.
- `Mavio/Features/Clips/ClipDeleteConfirmationView.swift`: retain existing delete semantics; share no state with stop confirmation.
- `Mavio/App/MainTabView.swift`: clear the parent Recording Toast when a Clips route becomes active.
- `Mavio/Design/MavioUI.swift`, `Mavio/Assets.xcassets/icon_clip_pause.imageset/`, `MavioTests/MavioUITests.swift`.

### Task 1: Define Immutable Batches and Queue Reduction

**Files:**
- Create: `Mavio/Features/Clips/ClipTaskQueue.swift`
- Create: `MavioTests/ClipTaskQueueTests.swift`

**Interfaces:**
- Produces: `ClipTaskOperation`, `ClipTaskBatch`, `ClipTaskItem`, `ClipTaskExecutionResult`, `ClipTaskExecuting`, `ClipTaskQueueEvent`, `ClipTaskQueue`.
- Consumes: ordered clip snapshots and an injected `ClipTaskExecuting`.

- [ ] **Step 1: Write failing FIFO/dedupe tests**

```swift
func testFIFOAndExactDuplicateSuppression() async {
    let executor = ControlledClipTaskExecutor()
    let queue = ClipTaskQueue(executor: executor)
    let ids = [UUID(), UUID()]
    XCTAssertTrue(queue.enqueue(.init(operation: .download, clipIDs: ids)))
    XCTAssertFalse(queue.enqueue(.init(operation: .download, clipIDs: ids)))
    XCTAssertTrue(queue.enqueue(.init(operation: .delete, clipIDs: ids)))
    await executor.finishActive()
    XCTAssertEqual(await executor.startedOperations, [.download, .delete])
}

func testSnapshotDoesNotChangeWhenSelectionChanges() {
    let ids = [UUID(), UUID()]
    let batch = ClipTaskBatch(operation: .download, clipIDs: ids)
    var selection = ids
    selection.removeAll()
    XCTAssertEqual(batch.clipIDs, ids)
}
```

- [ ] **Step 2: Run and verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipTaskQueueTests CODE_SIGNING_ALLOWED=NO
```

Expected: queue types are missing.

- [ ] **Step 3: Add exact batch/event interfaces**

```swift
enum ClipTaskOperation: String, Equatable, Sendable {
    case download, stitch, delete
}

struct ClipTaskBatch: Identifiable, Equatable, Sendable {
    let id: UUID
    let operation: ClipTaskOperation
    let clipIDs: [UUID]
    let originalBatchID: UUID

    init(id: UUID = UUID(), operation: ClipTaskOperation, clipIDs: [UUID], originalBatchID: UUID? = nil) {
        self.id = id
        self.operation = operation
        self.clipIDs = clipIDs
        self.originalBatchID = originalBatchID ?? id
    }

    var deduplicationKey: String {
        operation.rawValue + ":" + clipIDs.map(\.uuidString).joined(separator: ",")
    }
}

struct ClipTaskItem: Equatable, Sendable {
    let clipID: UUID
    let displayOrder: Int
    let title: String
    let duration: TimeInterval
    let thumbnailURL: URL?
}

struct ClipTaskQueueSnapshot: Equatable, Sendable {
    let active: ClipTaskBatch?
    let pending: [ClipTaskBatch]
    let failed: ClipTaskBatch?
}

enum ClipTaskQueueEvent: Equatable, Sendable {
    case batchStarted(ClipTaskBatch, ClipTaskItem)
    case itemChanged(ClipTaskBatch, ClipTaskItem, Double)
    case progress(ClipTaskBatch.ID, Double)
    case batchSucceeded(ClipTaskBatch)
    case batchFailed(ClipTaskBatch, failedIDs: [UUID])
    case batchStopped(ClipTaskBatch.ID)
    case idle
}

struct ClipTaskExecutionResult: Equatable, Sendable {
    let succeededIDs: [UUID]
    let failedIDs: [UUID]
}

@MainActor
protocol ClipTaskExecuting: AnyObject {
    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult
    func cancelCurrent() async
}
```

Implement `@MainActor @Observable final class ClipTaskQueue` with `activeBatch`, `pendingBatches`, `failedBatch`, `snapshot: ClipTaskQueueSnapshot`, `hasWork`, `enqueue`, `retryFailed`, `abandonFailed`, `stopCurrent`, `stopAll`, and event callback. Dedupe against active, failed, and pending keys. Start only one task.

- [ ] **Step 4: Add revalidation/order/skip tests**

Inject `resolveItems([UUID]) -> [ClipTaskItem]`. Verify missing IDs are pruned, remaining items sort by current `displayOrder`, empty batches skip silently, and stitch with fewer than two skips silently.

- [ ] **Step 5: Run tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipTaskQueueTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipTaskQueue.swift MavioTests/ClipTaskQueueTests.swift
git commit -m "feat(ios): add serial clips task queue"
```

### Task 2: Implement Truthful Download, Stitch, and Delete Execution

**Files:**
- Create: `Mavio/Features/Clips/ClipTaskExecutor.swift`
- Create: `MavioTests/ClipTaskExecutorTests.swift`
- Modify: `Mavio/Features/Clips/ClipExportService.swift`

**Interfaces:**
- Produces: concrete `ClipTaskExecutor` implementing the Task 1 protocol.
- Consumes: `ClipTaskExecuting`, `ClipExportService`, `AnalysisSessionCoordinator.deleteClip`, source/exports paths.

- [ ] **Step 1: Write failing progress tests**

```swift
func testDownloadMapsExportToNinetyFiveAndPhotosWriteToOneHundred() async throws {
    let adapter = RecordingClipTaskAdapter(exportProgress: [0, 0.5, 1])
    let executor = ClipTaskExecutor(adapter: adapter)
    let progress = ProgressRecorder()
    _ = await executor.execute(
        batch: .init(operation: .download, clipIDs: [adapter.clip.id]),
        items: [adapter.item],
        progress: { await progress.append($0) }
    )
    XCTAssertEqual(await progress.values, [0, 0.475, 0.95, 1])
}

func testBatchContinuesAfterItemFailure() async {
    let adapter = RecordingClipTaskAdapter(failingIDs: [secondID])
    let result = await ClipTaskExecutor(adapter: adapter).execute(
        batch: .init(operation: .download, clipIDs: [firstID, secondID, thirdID]),
        items: items,
        progress: { _ in }
    )
    XCTAssertEqual(result.succeededIDs, [firstID, thirdID])
    XCTAssertEqual(result.failedIDs, [secondID])
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Implement the concrete executor**

```swift
@MainActor
final class ClipTaskExecutor: ClipTaskExecuting {
    let sessionID: UUID
    let sourceURL: URL
    let paths: AnalysisSessionPaths
    let coordinator: AnalysisSessionCoordinator
    let exportService: ClipExportService

    func execute(
        batch: ClipTaskBatch,
        items: [ClipTaskItem],
        progress: @escaping @Sendable (Double) async -> Void
    ) async -> ClipTaskExecutionResult

    func cancelCurrent() async
}
```

Download processes items serially. For each equal share, map exporter 0...1 to item 0...0.95, hold during Photos write, then emit item completion. Stitch calls one exporter over ordered ranges and removes its temporary output after save/failure/cancel. Delete calls coordinator serially and advances only at each terminal result. Continue after individual errors; cancellation stops incomplete output but does not roll back saved Photos items or committed deletions.

- [ ] **Step 4: Add partial result, cancellation, and stitch tests**

Verify Photos write failure occurs after 95%, stitch true progress, serial order, deletion binary shares, and cancellation silence/cleanup.

- [ ] **Step 5: Run and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipTaskExecutorTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipTaskExecutor.swift Mavio/Features/Clips/ClipExportService.swift \
  MavioTests/ClipTaskExecutorTests.swift
git commit -m "feat(ios): execute clips batches truthfully"
```

### Task 3: Complete Queue Partial Failure, Retry, and Stop Semantics

**Files:**
- Modify: `Mavio/Features/Clips/ClipTaskQueue.swift`
- Modify: `MavioTests/ClipTaskQueueTests.swift`

**Interfaces:**
- Consumes: `ClipTaskExecutionResult`.
- Produces: failed-sub-batch pause/retry, current-only stop, and stop-all.

- [ ] **Step 1: Add failing behavior tests**

```swift
func testPartialFailurePausesLaterBatchAndRetryUsesOnlyFailedIDs() async {
    let executor = ControlledClipTaskExecutor()
    let queue = ClipTaskQueue(executor: executor)
    queue.enqueue(.init(operation: .download, clipIDs: [a, b, c]))
    queue.enqueue(.init(operation: .delete, clipIDs: [d]))
    await executor.finishActive(succeeded: [a, c], failed: [b])
    XCTAssertEqual(queue.failedBatch?.clipIDs, [b])
    XCTAssertEqual(await executor.startedOperations, [.download])
    queue.retryFailed()
    XCTAssertEqual((await executor.startedBatches).last?.clipIDs, [b])
}

func testStopCurrentPreservesQueueButStopAllClearsIt() async {
    let queue = ClipTaskQueue(executor: ControlledClipTaskExecutor())
    queue.enqueue(.init(operation: .download, clipIDs: [a]))
    queue.enqueue(.init(operation: .delete, clipIDs: [b]))
    await queue.stopCurrent()
    XCTAssertEqual(queue.activeBatch?.operation, .delete)
    await queue.stopAll()
    XCTAssertFalse(queue.hasWork)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Implement terminal rules**

On partial/complete failure, create one failed batch containing only failed IDs and preserve `originalBatchID`; do not start later batches. `retryFailed` executes that batch; eventual success emits success. `abandonFailed` clears it and starts next. `stopCurrent` cancels current only and starts next without outcome event. `stopAll` cancels current and clears pending/failed without outcome event. If IDs disappear before retry, prune/skip under Task 1 rules.

- [ ] **Step 4: Run tests three times and commit**

```bash
for i in 1 2 3; do
  xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
    -destination 'platform=iOS Simulator,name=iPhone 17' \
    -only-testing:MavioTests/ClipTaskQueueTests CODE_SIGNING_ALLOWED=NO || exit 1
done
git add Mavio/Features/Clips/ClipTaskQueue.swift MavioTests/ClipTaskQueueTests.swift
git commit -m "feat(ios): handle clips batch retry and stop"
```

### Task 4: Build the Feedback Presenter State Machine

**Files:**
- Create: `Mavio/Features/Clips/ClipsTaskFeedbackPresenter.swift`
- Create: `MavioTests/ClipsTaskFeedbackPresenterTests.swift`

**Interfaces:**
- Consumes: `ClipTaskQueueEvent` and injected sleep clock.
- Produces: `ClipsTaskCardState?`, `ClipsToastState?`, visibility transitions, and `clear()`.

- [ ] **Step 1: Write failing timing/drop tests**

```swift
func testToastTimerStartsAfterFadeInAndDropsConcurrentEvents() async {
    let clock = TestFeedbackClock()
    let presenter = ClipsTaskFeedbackPresenter(clock: clock)
    presenter.showToast(.success("Saved to Photos"))
    presenter.showToast(.failure("Delete Failed"))
    XCTAssertEqual(presenter.toast?.copy, "Saved to Photos")
    await clock.advance(by: .milliseconds(200))
    await clock.advance(by: .seconds(2))
    XCTAssertNil(presenter.toast)
    presenter.showToast(.failure("Delete Failed"))
    XCTAssertNil(presenter.toast)
    await clock.advance(by: .milliseconds(200))
    presenter.showToast(.failure("Delete Failed"))
    XCTAssertEqual(presenter.toast?.copy, "Delete Failed")
}

func testKeyboardAndPageLeaveDiscardFeedback() {
    let presenter = ClipsTaskFeedbackPresenter(clock: TestFeedbackClock())
    presenter.setKeyboardVisible(true)
    presenter.showToast(.success("Deleted"))
    XCTAssertNil(presenter.toast)
    presenter.consume(.batchStarted(batch, item))
    presenter.clear()
    XCTAssertNil(presenter.card)
    XCTAssertNil(presenter.toast)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Define presenter state**

```swift
struct ClipsTaskCardState: Equatable, Identifiable {
    enum Phase: Equatable { case active, failed }
    let id: UUID
    let batch: ClipTaskBatch
    let item: ClipTaskItem
    let title: String
    let metadata: String
    let progress: Double
    let phase: Phase
}

struct ClipsToastState: Equatable, Identifiable {
    let id: UUID
    let style: MavioToastStyle
    let copy: String

    static func success(_ copy: String, id: UUID = UUID()) -> Self {
        Self(id: id, style: .success, copy: copy)
    }

    static func failure(_ copy: String, id: UUID = UUID()) -> Self {
        Self(id: id, style: .warning, copy: copy)
    }
}

protocol ClipsFeedbackClock: Sendable {
    func sleep(for duration: Duration) async throws
}

struct ContinuousClipsFeedbackClock: ClipsFeedbackClock {
    func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}

@MainActor
@Observable
final class ClipsTaskFeedbackPresenter {
    private(set) var card: ClipsTaskCardState?
    private(set) var toast: ClipsToastState?
    let clock: any ClipsFeedbackClock

    init(clock: any ClipsFeedbackClock = ContinuousClipsFeedbackClock()) {
        self.clock = clock
    }

    func consume(_ event: ClipTaskQueueEvent)
    func showToast(_ toast: ClipsToastState)
    func setKeyboardVisible(_ visible: Bool)
    func clear()
}
```

Card appearance/disappearance is 0.20s opacity; content/progress replacement 0.10s crossfade; keep first display at least 0.6s. If next batch exists, retain card and crossfade content while showing the prior success Toast exactly 8pt above it. If none, fade the card out before showing the Toast at the physical-bottom anchor. Failure event shows the failed card and warning Toast together. Use `MavioToastMotion.fadeDelay` for the 0.20s fade, wait 2s after fade-in, fade out, then drop arrivals for 0.2s. Visible/cooldown/keyboard arrivals are consumed and discarded.

- [ ] **Step 4: Add minimum-hold, queued-handoff, failure, obscured-timer tests**

Full-screen/modal visibility must not pause the clock. `clear()` cancels timers and discards current/pending feedback.

- [ ] **Step 5: Run and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipsTaskFeedbackPresenterTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipsTaskFeedbackPresenter.swift MavioTests/ClipsTaskFeedbackPresenterTests.swift
git commit -m "feat(ios): model clips task feedback timing"
```

### Task 5: Render the Approved Task Card with the Shared Toast

**Files:**
- Create: `Mavio/Features/Clips/ClipsTaskCardView.swift`
- Test: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: presenter card/toast state plus `MavioToastOverlay`, `MavioToastStyle`, and `MavioToastAnchor` from `Mavio/Design/MavioToast.swift`.
- Produces: a nonblocking task-card view and the view-layer task-card frame used by the shared Toast anchor.

- [ ] **Step 1: Add failing layout/copy tests**

```swift
func testClipsTaskCardLayout() {
    XCTAssertEqual(ClipsTaskFeedbackLayout.horizontalInset, 16)
    XCTAssertEqual(ClipsTaskFeedbackLayout.cardHeight, 78)
    XCTAssertEqual(ClipsTaskFeedbackLayout.thumbnailSize, CGSize(width: 62, height: 46))
    XCTAssertEqual(ClipsTaskFeedbackLayout.thumbnailLeading, 16)
    XCTAssertEqual(ClipsTaskFeedbackLayout.thumbnailTop, 16)
    XCTAssertEqual(ClipsTaskFeedbackLayout.closeHitSize, 18)
    XCTAssertEqual(MavioToastLayout.taskCardSpacing, 8)
}

func testOutcomeCopy() {
    XCTAssertEqual(ClipsTaskCopy.success(for: .download), "Saved to Photos")
    XCTAssertEqual(ClipsTaskCopy.success(for: .stitch), "Saved to Photos")
    XCTAssertEqual(ClipsTaskCopy.success(for: .delete), "Deleted")
    XCTAssertEqual(ClipsTaskCopy.failure(for: .stitch), "Create Video Failed")
    XCTAssertEqual(ClipsToastState.success("Deleted").style, .success)
    XCTAssertEqual(ClipsToastState.failure("Delete Failed").style, .warning)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Implement task card**

At 375pt reference width use horizontal inset16, responsive width `screenWidth - 32`, height78, `rgba(32,32,38,1)`, 1pt inside white5% border, Lanhu corner treatment, thumbnail62x46 at leading/top16, Inter Medium13 white title, Inter Regular11 `rgba(114,114,133,1)` metadata, approved progress track, untinted close/retry, and 18x18 X hit target. Multi-item cards replace thumbnail/title/metadata with the currently processed clip. Stitch title is `Creating video` with first thumbnail plus selected-count/aggregate-duration metadata.

Expose exact actions `onCloseActive`, `onRetryFailed`, and `onCloseFailed`. Active X opens stop-current confirmation. Failed Retry calls `queue.retryFailed()`; failed X calls `queue.abandonFailed()`, discards that failed sub-batch, and starts the next queued batch. A failure card does not repeat failure copy; its simultaneously visible toast carries `Download Failed`, `Create Video Failed`, or `Delete Failed`.

- [ ] **Step 4: Compose the shared Toast without a feature-specific renderer**

Render `MavioToastOverlay(text: toast.copy, style: toast.style, anchor: anchor)`. Compute `anchor` in the same `GeometryReader` that renders the task card: use `.aboveTaskCard(taskCardFrame)` for every success or warning Toast while a card is visible, and `.screenBottom` otherwise. Do not store the card `CGRect` in `ClipsTaskFeedbackPresenter` or `ClipsFeatureModel`. The shared component supplies the approved success/warning appearance, noninteractive behavior, physical-bottom 34pt anchor, card gap 8pt, and opacity-only motion. Do not duplicate those values in `ClipsTaskFeedbackLayout`.

- [ ] **Step 5: Run UI tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipsTaskCardView.swift MavioTests/MavioUITests.swift
git commit -m "feat(ios): render clips task card and toast"
```

### Task 6: Add Stop-Current and Leave-Stop-All Confirmation

**Files:**
- Create: `Mavio/Features/Clips/ClipStopConfirmationView.swift`
- Create: `MavioTests/ClipStopConfirmationTests.swift`
- Modify: `Mavio/Features/Clips/ClipsFeatureModel.swift`

**Interfaces:**
- Produces: `ClipStopRequest`, operation-specific copy, Continue/Stop actions, and stale auto-dismiss.
- Consumes: queue active operation and terminal events.

- [ ] **Step 1: Write failing request/copy tests**

```swift
func testStopCopyIsOperationSpecific() {
    XCTAssertEqual(ClipStopCopy.title(for: .download), "Stop downloading?")
    XCTAssertEqual(
        ClipStopCopy.message(for: .download),
        "Your download is still in progress. Are you sure you want to stop?"
    )
    XCTAssertEqual(ClipStopCopy.title(for: .delete), "Stop deleting?")
    XCTAssertEqual(ClipStopCopy.title(for: .stitch), "Stop creating video?")
}

func testContinueLeavesQueueUntouched() {
    let fixture = makeFixture()
    fixture.model.requestStopCurrent()
    let before = fixture.queue.snapshot
    fixture.model.continueCurrentTask()
    XCTAssertNil(fixture.model.stopRequest)
    XCTAssertEqual(fixture.queue.snapshot, before)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Define request semantics**

```swift
enum ClipStopScope: Equatable { case currentBatch, allAndLeave }

struct ClipStopRequest: Identifiable, Equatable {
    let id: UUID
    let batchID: UUID
    let operation: ClipTaskOperation
    let scope: ClipStopScope
}
```

X creates `.currentBatch`; back/edge-leave creates `.allAndLeave`. Continue only clears the modal. Stop-current awaits `queue.stopCurrent()`, preserves later batches, stays on Clips, and emits no toast. Stop-all awaits `queue.stopAll()`, clears feedback, then calls `flow.showHome()`. If the referenced batch terminal event arrives first, dismiss the stale request and let the result win.

The active task continues while either stop confirmation is visible; presenting the modal never cancels or pauses the executor.

- [ ] **Step 4: Render index31 confirmation**

Use black0.60 scrim and centered card. Reuse the established 283x226, radius24, white5% border, 24pt content inset, 235x52 primary capsule, 0.20s opacity/0.96-scale presentation treatment from `ClipDeleteConfirmationLayout`, but show operation copy, primary `Continue`, and secondary `Stop`. Delete confirmation and stop confirmation remain distinct state and actions.

- [ ] **Step 5: Test and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipStopConfirmationTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipStopConfirmationView.swift \
  Mavio/Features/Clips/ClipsFeatureModel.swift MavioTests/ClipStopConfirmationTests.swift
git commit -m "feat(ios): confirm stopping clips tasks"
```

### Task 7: Replace Model Operations With Queue Enqueue Commands

**Files:**
- Modify: `Mavio/Features/Clips/ClipsFeatureModel.swift`
- Modify: `Mavio/Features/Clips/ClipsPlayerViews.swift`
- Modify: `MavioTests/ClipDeleteConfirmationTests.swift`
- Test: `MavioTests/ClipTaskQueueTests.swift`

**Interfaces:**
- Consumes: queue/executor/presenter.
- Produces: operation entry points that snapshot immutable ordered IDs while selection remains interactive.

- [ ] **Step 1: Add failing integration tests**

```swift
func testOperationButtonsQueueLaterSnapshotsWhileWorkRuns() async throws {
    let fixture = try await makeClipsFixture()
    fixture.model.downloadSelectedClips()
    fixture.model.toggleSelection(fixture.thirdClip)
    fixture.model.deleteSelectedClips()
    XCTAssertEqual(fixture.queue.snapshot.pending.map(\.operation), [.delete])
}

func testDeleteConfirmationDoesNotPauseDownload() async throws {
    let fixture = try await makeClipsFixture()
    fixture.model.downloadCurrentClip()
    fixture.model.deleteCurrentClip()
    XCTAssertNotNil(fixture.model.pendingDeletionRequest)
    XCTAssertEqual(fixture.queue.snapshot.active?.operation, .download)
}
```

- [ ] **Step 2: Run and verify RED**

Expected: current `isInteractionLocked` guards reject the second action.

- [ ] **Step 3: Remove old operation ownership**

Delete `operationTask`, `operationProgress`, `operationLabel`, `isExporting`, bulk retry arrays, and save/delete result Alert cases. Keep playback failure and Photos-permission Alert.

Entry methods become:

```swift
func downloadCurrentClip() {
    guard let id = currentClip?.id else { return }
    queue.enqueue(.init(operation: .download, clipIDs: [id]))
}

func downloadSelectedClips() {
    queue.enqueue(.init(operation: .download, clipIDs: selectedClips.map(\.id)))
}

func stitchSelectedClips() {
    queue.enqueue(.init(operation: .stitch, clipIDs: selectedClips.map(\.id)))
}
```

Confirmed delete still uses `ClipDeleteConfirmationView`; after its 0.20s dismissal enqueue `.delete` with captured IDs. Do not gate selection, Select all, Cancel, operation buttons, section switching, or row interactions on active work. Modal/full-screen guards remain.

- [ ] **Step 4: Apply delete events to player/list**

For each committed deletion, remove the row with existing 0.20s animation. If active clip was deleted, configure the next surviving source-ordered clip paused at its start and 1x; if none, retain no-resource state. Remove committed IDs from multi-selection. Never roll back successful deletions because another item failed.

- [ ] **Step 5: Test and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipTaskQueueTests \
  -only-testing:MavioTests/ClipDeleteConfirmationTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipsFeatureModel.swift \
  Mavio/Features/Clips/ClipsPlayerViews.swift MavioTests/ClipDeleteConfirmationTests.swift
git commit -m "refactor(ios): enqueue nonblocking clips operations"
```

### Task 8: Compose Feedback, Player, and Confirmation Layers

**Files:**
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Test: `MavioTests/MavioUITests.swift`
- Test: `MavioTests/ClipStopConfirmationTests.swift`

**Interfaces:**
- Consumes: model queue/presenter/stop request.
- Produces: approved layer order, keyboard suppression, page-leave clearing, and leave interception.

- [ ] **Step 1: Add failing policy tests**

```swift
func testFeedbackLayerOrder() {
    XCTAssertLessThan(ClipsLayer.content.rawValue, ClipsLayer.feedback.rawValue)
    XCTAssertLessThan(ClipsLayer.feedback.rawValue, ClipsLayer.fullScreenPlayer.rawValue)
    XCTAssertLessThan(ClipsLayer.fullScreenPlayer.rawValue, ClipsLayer.confirmation.rawValue)
}

func testEnteringClipsDismissesParentRecordingToast() {
    XCTAssertTrue(MainTabToastRoutePolicy.shouldDismissRecordingToast(entering: [.clips(sessionID)]))
    XCTAssertFalse(MainTabToastRoutePolicy.shouldDismissRecordingToast(entering: [.analysis(sessionID)]))
}

func testBackWithWorkRequestsStopAll() {
    let fixture = makeFixture(hasWork: true)
    fixture.model.attemptLeave()
    XCTAssertEqual(fixture.model.stopRequest?.scope, .allAndLeave)
    XCTAssertFalse(fixture.flow.path.isEmpty)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Replace the old HUD with explicit layers**

```swift
enum ClipsLayer: Double {
    case content = 0
    case feedback = 10
    case fullScreenPlayer = 20
    case confirmation = 30
}
```

Remove `operationProgress(_:)`, its scrim/percentage/Cancel, and the invisible interaction blocker. Put card/shared-Toast at zIndex10, full-screen at20, and delete/stop confirmations at30. Feedback timers continue while covered. Feedback does not blur Clips. The card and Toast must be in the same local `GeometryReader` so every visible card supplies the shared `.aboveTaskCard` anchor.

- [ ] **Step 4: Handle keyboard and departure**

Observe keyboard notifications and call `presenter.setKeyboardVisible`; events arriving while visible are discarded. On actual departure call `presenter.clear()`. Do not clear for full-screen player or delete confirmation.

Add a route-only policy beside `MainTabView` so the parent Toast ownership rule is independently testable:

```swift
enum MainTabToastRoutePolicy {
    static func shouldDismissRecordingToast(entering path: [HomeRoute]) -> Bool {
        guard case .clips? = path.last else { return false }
        return true
    }
}
```

Call it at the start of `MainTabView.handleRouteTransition` before the existing session-ID early return, because a route transition may enter Clips for the same Session ID:

```swift
if MainTabToastRoutePolicy.shouldDismissRecordingToast(entering: current) {
    recordingIntegration.dismissToast()
}
```

The cleared Recording Toast is not restored when Clips later leaves.

- [ ] **Step 5: Intercept all leave attempts**

Back calls `attemptLeave()`. With no work, persist/pause and leave. With work, show stop-all confirmation. Disable direct interactive pop while work exists and add an edge-pan attempt bridge that invokes the same policy rather than bypassing it.

- [ ] **Step 6: Test and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipStopConfirmationTests \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
git add Mavio/App/MainTabView.swift Mavio/Features/Clips/ClipsView.swift \
  MavioTests/ClipStopConfirmationTests.swift MavioTests/MavioUITests.swift
git commit -m "feat(ios): layer clips task feedback"
```

### Task 9: Add and Use the Supplied Shared Pause Asset

**Files:**
- Add: `Mavio/Assets.xcassets/icon_clip_pause.imageset/Frame.png`
- Add: `Mavio/Assets.xcassets/icon_clip_pause.imageset/Frame@2x.png`
- Add: `Mavio/Assets.xcassets/icon_clip_pause.imageset/Frame@3x.png`
- Add: `Mavio/Assets.xcassets/icon_clip_pause.imageset/Contents.json`
- Modify: `Mavio/Design/MavioUI.swift`
- Modify: `Mavio/Features/Clips/ClipsPlayerViews.swift`
- Test: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: `/Users/leoqin/Downloads/倍速_slices/Frame.png`, `Frame@2x.png`, and `Frame@3x.png`.
- Produces: `MavioUI.Assets.iconClipPause == "icon_clip_pause"`.

- [ ] **Step 1: Add failing asset tests**

```swift
func testClipPauseAssetContract() {
    XCTAssertEqual(MavioUI.Assets.iconClipPause, "icon_clip_pause")
    XCTAssertNotNil(UIImage(named: MavioUI.Assets.iconClipPause))
    XCTAssertEqual(ClipVideoControlMetrics.iconSize, 14)
    XCTAssertEqual(ClipVideoControlMetrics.hitSize, 22)
}
```

- [ ] **Step 2: Run `MavioUITests` and verify RED**

- [ ] **Step 3: Create the exact scale set**

```json
{
  "images" : [
    { "filename" : "Frame.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "Frame@2x.png", "idiom" : "universal", "scale" : "2x" },
    { "filename" : "Frame@3x.png", "idiom" : "universal", "scale" : "3x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
```

Create `Contents.json` with `apply_patch`, then copy the supplied binaries unchanged. Verify dimensions are 14/28/42px.

- [ ] **Step 4: Replace only the shared pause branch**

```swift
if controller.isPlaying {
    Image(MavioUI.Assets.iconClipPause)
        .resizable()
        .scaledToFit()
} else {
    Image(MavioUI.Assets.iconClipPlay)
        .resizable()
        .scaledToFit()
}
```

Keep the existing `.frame(width: 14, height: 14).frame(width: 22, height: 22)`. Do not tint, redraw, or alter behavior. Shared `ClipVideoControls` covers Clips main, Full Video, and single Clip full-screen.

- [ ] **Step 5: Audit, test, and commit**

```bash
! rg -n 'pause\.fill' Mavio/Features/Clips
sips -g pixelWidth -g pixelHeight Mavio/Assets.xcassets/icon_clip_pause.imageset/Frame*.png
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
git add Mavio/Assets.xcassets/icon_clip_pause.imageset Mavio/Design/MavioUI.swift \
  Mavio/Features/Clips/ClipsPlayerViews.swift MavioTests/MavioUITests.swift
git commit -m "feat(ios): use local clips pause icon"
```

### Task 10: Preserve Clips and Summary Behavior During Work

**Files:**
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Modify: `Mavio/Features/Clips/ClipsFeatureModel.swift`
- Modify: `MavioTests/ClipsSummaryPresentationTests.swift`
- Test: `MavioTests/ClipTaskQueueTests.swift`

**Interfaces:**
- Consumes: queue/feedback integration.
- Produces: unchanged playback/list/summary semantics with controls enabled during work.

- [ ] **Step 1: Add failing regressions**

```swift
func testSectionSwitchDoesNotDependOnQueueWork() {
    let decision = ClipsSectionSelectionPolicy.decision(
        current: .clips,
        target: .summary,
        hasBlockingOverlay: false
    )
    XCTAssertEqual(decision?.section, .summary)
}

func testSelectionAndLaterBatchRemainAvailable() async throws {
    let fixture = try await makeClipsFixture()
    fixture.model.downloadCurrentClip()
    fixture.model.enterMultiSelect()
    fixture.model.toggleAllSelections()
    fixture.model.stitchSelectedClips()
    XCTAssertEqual(fixture.queue.snapshot.pending.count, 1)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Remove work-state gates but keep modal gates**

Remove `isInteractionLocked` from section policy, page hit-testing, selection methods, overlay presentation, and operation buttons. Retain full-screen, delete-confirmation, and stop-confirmation guards where actions would overlap incoherently. Playback continues unless the existing user action explicitly pauses it.

- [ ] **Step 4: Run regressions and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipTaskQueueTests \
  -only-testing:MavioTests/ClipDeleteConfirmationTests \
  -only-testing:MavioTests/ClipsFormattingTests \
  -only-testing:MavioTests/ClipsSummaryPresentationTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Clips/ClipsView.swift Mavio/Features/Clips/ClipsFeatureModel.swift \
  MavioTests/ClipTaskQueueTests.swift MavioTests/ClipsSummaryPresentationTests.swift
git commit -m "test(ios): preserve clips behavior during tasks"
```

### Task 11: Final Queue, Visual, and Device Verification

**Files:**
- Modify only files required to fix verification failures.

**Interfaces:**
- Consumes: Tasks 1-10.
- Produces: verified queue/feedback/player behavior.

- [ ] **Step 1: Audit obsolete paths**

```bash
! rg -n 'operationProgress\(|isExporting|operationLabel|pause\.fill|partialDownload|partialDelete|unableToSaveBulk|unableToDeleteBulk' Mavio/Features/Clips
rg -n 'ClipTaskQueue|ClipsTaskFeedbackPresenter|ClipStopRequest|iconClipPause' Mavio MavioTests
```

Expected: first search has no matches; second shows all new seams and tests.

- [ ] **Step 2: Run focused and full tests**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/ClipTaskQueueTests \
  -only-testing:MavioTests/ClipTaskExecutorTests \
  -only-testing:MavioTests/ClipsTaskFeedbackPresenterTests \
  -only-testing:MavioTests/ClipStopConfirmationTests \
  -only-testing:MavioTests/ClipDeleteConfirmationTests \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

Expected: both report `** TEST SUCCEEDED **`.

- [ ] **Step 3: Build simulator and signed device**

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

Then use the configured development team and connected iPhone destination for a signed Debug build.

- [ ] **Step 4: Verify the real-device matrix**

Exercise single/batch download, stitch, delete, partial failure/retry, exact duplicate taps, queued batches, current-only Stop, leave Stop-all, stale confirmation, keyboard suppression, full-screen/modal layering, card content swaps, 0.6s minimum hold, toast drop/cooldown, page-leave clearing, and pause icon in all three player contexts. Confirm no operation locks selection or buttons.

- [ ] **Step 5: Review scope and commit only integration fixes**

```bash
git diff --check
git status --short
git diff --stat
git add Mavio/Features/Clips Mavio/Design/MavioUI.swift \
  Mavio/Assets.xcassets/icon_clip_pause.imageset MavioTests
git commit -m "test(ios): verify clips task feedback flow"
```
