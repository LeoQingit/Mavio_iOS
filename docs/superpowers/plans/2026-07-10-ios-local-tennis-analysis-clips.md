# iOS Local Tennis Analysis and Clips Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Vendor the real local tennis-analysis package into Mavio, run truthful on-device analysis for user-owned Sessions, and deliver the approved Upload and Clips workflows with bounded original-video playback and on-demand exports.

**Architecture:** A vendored Swift Package owns audio detection, hit deduplication, range planning, checkpointable analysis, thumbnails, and range export. The app owns authenticated user scoping, Photos import, Session persistence, navigation, Upload rendering, AVPlayer state, Photos saves, and Clips interactions. Analysis and export remain separate so zero hits is a successful empty result and no clip file is generated until requested.

**Tech Stack:** Swift 5.10, SwiftPM, SwiftUI, Observation, AVFoundation, CoreMedia, Core ML, SoundAnalysis, PhotosUI, Photos, CoreTransferable, CryptoKit, XCTest, iOS 17+.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens`.
- Preserve all existing dirty-worktree changes. Stage and commit only paths owned by the current task.
- Never modify `/Users/leoqin/Developer/MavioTennisAnalysis`; copy its current working-tree production inputs exactly once.
- Do not use an absolute local Package reference. The canonical package path is `Packages/MavioTennisAnalysis`.
- No timer-driven mock progress, mock hit counts, mock clip counts, or mock analysis results.
- Do not upload the selected source or analysis artifacts to a remote service; this batch is fully on-device.
- Five analysis stages are equal: each contributes exactly 20%.
- Zero hits is success: Upload reaches 100%, displays 0 hits and 0 clips, and does not navigate.
- Non-empty success enters Clips with Clip 01 selected, paused at its source start.
- Clip playback uses the original source URL and stops at the source-range end, then rewinds to the range start and remains paused.
- Summary remains visible but disabled; no Summary page or Summary view model is created.
- Production Session ownership uses only `/users/me` `UserView.id`.
- Debug identity requires `DEBUG` plus an explicit non-empty `MAVIO_DEBUG_USER_ID` environment value.
- Persist `CMTime` as `value + timescale`, not as floating-point seconds alone.
- Session files use `FileProtectionType.completeUntilFirstUserAuthentication` and are excluded from backup.
- Clip downloads export separate videos. Stitch requires at least two clips and produces one video ordered by source time.
- Use Lanhu values and existing Mavio tokens exactly. Do not replace provided icons with SF Symbols or hand-drawn approximations.
- Do not begin Clips UI implementation until the user has explicitly confirmed a complete parameter table. Screenshot scaling, proportional conversion, interpolation, visual estimation, and deriving one value from another are prohibited.
- The custom tab bar remains unchanged on root tabs and is hidden for picker, Upload, Clips, and playback overlays.
- Photos access requests `.readWrite` because the approved workflow needs full-library selection plus export.
- Batch download and deletion allow partial success. Batch progress advances by completed-item count and does not expose per-item fractional progress.
- The Clips shared toast and blocking-HUD visuals are deferred to the separately approved feedback-system pass. Photos-permission and playback-failure prompts use the shared in-app dialog; keep other operation state and actionable feedback paths unchanged.

## Target File Structure

```text
Packages/MavioTennisAnalysis/
  Package.swift
  Sources/MavioTennisCore/
  Sources/MavioTennisAudio/
  Sources/MavioVideoClipper/
  Tests/

Mavio/Domain/
  UserCore.swift
  AnalysisSession.swift
  PersistedMediaTime.swift

Mavio/Features/Analysis/
  AnalysisSessionStore.swift
  AnalysisSessionCoordinator.swift
  DebugUserBootstrap.swift
  ImportedVideo.swift
  PhotoVideoImporter.swift
  VideoPickerView.swift
  UploadAnalysisView.swift
  AnalysisProgressRing.swift
  AnalysisStageList.swift
  AnalysisSessionCard.swift
  BlockingProgressHUD.swift

Mavio/Features/Clips/
  ClipPlaybackController.swift
  ClipPlayerSurface.swift
  ClipsFeatureModel.swift
  ClipsView.swift
  ClipsTimelineView.swift
  ClipPlayerCard.swift
  ClipRow.swift
  ClipSelectionSummaryView.swift
  ClipExportCoordinator.swift
  PhotoLibrarySaver.swift

MavioTests/
  AnalysisSessionStoreTests.swift
  AnalysisSessionCoordinatorTests.swift
  PhotoVideoImporterTests.swift
  ClipPlaybackControllerTests.swift
  ClipsFeatureModelTests.swift
  ClipExportCoordinatorTests.swift
```

---

## Phase 0: Preserve the Approved UI Baseline

### Task 0: Commit the Existing Intentional Worktree Changes

**Files:**
- Preserve: `Mavio/**`
- Preserve: `MavioTests/**`
- Preserve: `Mavio.xcodeproj/project.pbxproj`
- Preserve: `docs/superpowers/plans/**`
- Preserve: `docs/superpowers/specs/**`
- Exclude: `tmp/**`

**Interfaces:**
- Produces: a clean, reviewable baseline commit for the already approved authentication, Home, Profile, design-token, and asset work.
- Protects: all later task commits from accidentally mixing pre-existing UI changes with tennis-analysis changes.

- [ ] **Step 1: Inspect the existing changes before staging**

Run:

```bash
git status --short
git diff --stat
git diff -- Mavio.xcodeproj/project.pbxproj Mavio MavioTests
find Mavio/Assets.xcassets -mindepth 1 -maxdepth 1 -type d | sort
```

Expected: the listed changes are the current approved Mavio UI, assets, fonts, tests, and design documents. `tmp/` is local inspection output and must remain untracked.

- [ ] **Step 2: Stage only the intentional baseline paths**

```bash
git add Mavio MavioTests Mavio.xcodeproj/project.pbxproj \
  docs/superpowers/plans docs/superpowers/specs
if git diff --cached --name-only | rg '^tmp/'; then
  echo 'tmp/ must not be committed' >&2
  exit 1
fi
git diff --cached --check
git diff --cached --stat
```

Expected: no `tmp/` path, whitespace error, generated build output, or unrelated repository path is staged.

- [ ] **Step 3: Commit the preserved baseline**

```bash
git commit -m "feat: preserve current iOS UI baseline"
git status --short
```

Expected: the commit succeeds and only `?? tmp/` may remain. Do not delete or stage `tmp/` during this implementation.

---

## Phase 1: Vendor and Deepen MavioTennisAnalysis

### Task 1: Vendor the Verified Package Snapshot and Wire Xcode

**Files:**
- Create: `Packages/MavioTennisAnalysis/Package.swift`
- Create: `Packages/MavioTennisAnalysis/Sources/**`
- Create: `Packages/MavioTennisAnalysis/Tests/**`
- Modify: `Mavio.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: local package product `MavioVideoClipper` available to both `Mavio` and `MavioTests`.
- Preserves: all 23 existing package tests and the legacy `TennisHitVideoClipper` API.

- [ ] **Step 1: Re-run the source-package baseline**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/MavioTennisAnalysis
```

Expected: 23 tests pass. Record the total in the task notes; do not clean or modify the source repository.

- [ ] **Step 2: Copy only production package inputs**

Run from the iOS worktree:

```bash
mkdir -p Packages/MavioTennisAnalysis
rsync -a \
  --exclude '.DS_Store' \
  --exclude '.build' \
  --exclude '.swiftpm' \
  --exclude '.git' \
  --exclude 'Demo' \
  --exclude 'README.md' \
  --exclude 'docs' \
  /Users/leoqin/Developer/MavioTennisAnalysis/Package.swift \
  /Users/leoqin/Developer/MavioTennisAnalysis/Sources \
  /Users/leoqin/Developer/MavioTennisAnalysis/Tests \
  Packages/MavioTennisAnalysis/
```

Expected: `Package.swift`, all current modified/untracked production source files, the Core ML model, and tests exist under the vendored package. No Demo or generated file exists there.

- [ ] **Step 3: Verify the vendored snapshot before changing it**

Run:

```bash
diff -qr --exclude='.DS_Store' \
  /Users/leoqin/Developer/MavioTennisAnalysis/Sources \
  Packages/MavioTennisAnalysis/Sources
diff -qr --exclude='.DS_Store' \
  /Users/leoqin/Developer/MavioTennisAnalysis/Tests \
  Packages/MavioTennisAnalysis/Tests
cmp /Users/leoqin/Developer/MavioTennisAnalysis/Package.swift \
  Packages/MavioTennisAnalysis/Package.swift
```

Expected: all three commands produce no output and exit 0.

- [ ] **Step 4: Prove the vendored baseline passes**

Run:

```bash
swift test --package-path Packages/MavioTennisAnalysis
```

Expected: the same 23 tests pass.

- [ ] **Step 5: Add the local package product to Xcode**

Modify `project.pbxproj` using these stable object IDs:

```text
A30000000000000000000013 = XCLocalSwiftPackageReference Packages/MavioTennisAnalysis
A30000000000000000000014 = XCSwiftPackageProductDependency MavioVideoClipper
A30000000000000000000015 = PBXBuildFile MavioVideoClipper in app Frameworks
A30000000000000000000016 = PBXBuildFile MavioVideoClipper in test Frameworks
```

Add `A300...13` to `packageReferences`, `A300...14` to both targets' `packageProductDependencies`, and the two build files to their respective Frameworks phases. Do not add Core or Audio separately; they are transitive dependencies of `MavioVideoClipper`.

- [ ] **Step 6: Verify package resolution and app compilation**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/Mavio-vendored-package build
```

Expected: `BUILD SUCCEEDED` and the resolved package list contains `MavioTennisAnalysis` at the relative local path.

- [ ] **Step 7: Commit only the vendored baseline and Xcode wiring**

```bash
git add Packages/MavioTennisAnalysis Mavio.xcodeproj/project.pbxproj
git commit -m "chore: vendor tennis analysis package"
```

### Task 2: Add Analysis Models, Equal Progress, Deduplication, and Empty Plans

**Files:**
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisVideoAnalysisModels.swift`
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/OverlappingHitDeduplicator.swift`
- Modify: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/HitIntervalClipPlanner.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisVideoAnalysisProgressTests.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/OverlappingHitDeduplicatorTests.swift`
- Modify: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/HitIntervalClipPlannerTests.swift`

**Interfaces:**

```swift
public enum TennisVideoAnalysisStage: Int, CaseIterable, Codable, Sendable {
    case preparingVideo
    case detectingBallHits
    case creatingClips
    case generatingSummary
    case finalizingResults

    public var title: String {
        switch self {
        case .preparingVideo: "Preparing video"
        case .detectingBallHits: "Detecting ball hits"
        case .creatingClips: "Creating clips"
        case .generatingSummary: "Generating summary"
        case .finalizingResults: "Finalizing results"
        }
    }
}

public struct TennisVideoAnalysisProgress: Sendable, Equatable {
    public let stage: TennisVideoAnalysisStage
    public let stageFraction: Double
    public let overallFraction: Double
    public let detectedHitCount: Int
    public let clipCount: Int

    public init(
        stage: TennisVideoAnalysisStage,
        stageFraction: Double,
        detectedHitCount: Int,
        clipCount: Int
    )
}

public struct TennisVideoAnalysisOptions: Sendable, Equatable {
    public static let currentVersion = 1
    public static let `default` = TennisVideoAnalysisOptions()
    public var audioDetection: TennisAudioHitDetectionOptions
    public var clipping: VideoClipperOptions
}

public struct TennisVideoAnalysisHit: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let timeRange: CMTimeRange
    public let confidence: Double
    public let label: String
}

public struct TennisVideoAnalysisClip: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let displayOrder: Int
    public let sourceRange: CMTimeRange
    public let memberHitIDs: [UUID]
    public let thumbnailURL: URL
}

public struct TennisVideoAnalysisResult: Sendable, Equatable {
    public let optionsVersion: Int
    public let originalDuration: CMTime
    public let hits: [TennisVideoAnalysisHit]
    public let clips: [TennisVideoAnalysisClip]
    public let keepRanges: [CMTimeRange]
    public let removedRanges: [CMTimeRange]
    public let activeDuration: CMTime
    public let deadDuration: CMTime
    public let reviewReductionFraction: Double
    public let detectionReport: TennisAudioDetectionReport
}

struct OverlappingHitDeduplicator: Sendable {
    func deduplicate(_ hits: [TennisHit]) -> [TennisHit]
}
```

- [ ] **Step 1: Write failing progress tests**

Add tests that construct every stage at fractions `-1`, `0.5`, and `2` and assert clamping and the exact formula:

```swift
func testEachStageOwnsExactlyTwentyPercent() {
    for stage in TennisVideoAnalysisStage.allCases {
        let progress = TennisVideoAnalysisProgress(
            stage: stage,
            stageFraction: 0.5,
            detectedHitCount: 3,
            clipCount: 1
        )
        XCTAssertEqual(
            progress.overallFraction,
            (Double(stage.rawValue) + 0.5) / 5,
            accuracy: 0.000_001
        )
    }
}
```

- [ ] **Step 2: Write failing deduplication tests**

Cover a transitive overlap chain, equal boundary without overlap, unsorted input, and highest-confidence selection:

```swift
func testConnectedOverlapsBecomeOneHighestConfidenceHit() {
    let result = OverlappingHitDeduplicator().deduplicate([
        hit(start: 0.25, duration: 0.5, confidence: 0.80),
        hit(start: 0.00, duration: 0.5, confidence: 0.76),
        hit(start: 0.60, duration: 0.4, confidence: 0.91)
    ])
    XCTAssertEqual(result.count, 1)
    XCTAssertEqual(result[0].confidence, 0.91)
}
```

- [ ] **Step 3: Change the planner's zero-hit expectation**

Replace `testEmptyHitsKeepFullAsset` with a test asserting:

```swift
XCTAssertTrue(plan.keepRanges.isEmpty)
XCTAssertEqual(plan.removedRanges.count, 1)
assertRange(plan.removedRanges[0], start: 0, end: 30)
```

Keep `TennisHitVideoClipper.makeValidatedPlan` legacy behavior covered by its existing no-hit error test.

- [ ] **Step 4: Run the focused tests and observe RED**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisVideoAnalysisProgressTests|OverlappingHitDeduplicatorTests|HitIntervalClipPlannerTests'
```

Expected: compile failures for missing types plus the old planner behavior failure.

- [ ] **Step 5: Implement the models and deduplicator**

Clamp `stageFraction` to `0...1`, calculate `overallFraction` in the initializer, and sort hits by start time. A new hit joins the current group only when `hit.timeRange.start < currentGroupEnd`; equality is not overlap. Track the maximum group end so transitive overlaps remain one group, and retain the group's highest-confidence hit.

- [ ] **Step 6: Make an empty planner result successful**

In `HitIntervalClipPlanner.makePlan`, return:

```swift
ClipPlan(
    keepRanges: [],
    removedRanges: clampedDuration > .zero
        ? [CMTimeRange(start: .zero, end: clampedDuration)]
        : []
)
```

Do not alter the legacy high-level clipper's validation method.

- [ ] **Step 7: Run focused and full package tests**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisVideoAnalysisProgressTests|OverlappingHitDeduplicatorTests|HitIntervalClipPlannerTests'
swift test --package-path Packages/MavioTennisAnalysis
```

Expected: focused tests and all legacy tests pass.

- [ ] **Step 8: Commit**

```bash
git add Packages/MavioTennisAnalysis
git commit -m "feat: add tennis analysis result semantics"
```

### Task 3: Make Audio Detection Progress-Aware and Cancellable

**Files:**
- Modify: `Packages/MavioTennisAnalysis/Sources/MavioTennisAudio/AssetAudioBufferReader.swift`
- Modify: `Packages/MavioTennisAnalysis/Sources/MavioTennisAudio/TennisAudioHitDetector.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioTennisAudioTests/AssetAudioBufferReaderTests.swift`
- Create: `Packages/MavioTennisAnalysis/Sources/MavioTennisTestSupport/TestMediaFactory.swift`
- Modify: `Packages/MavioTennisAnalysis/Package.swift`

**Interfaces:**

```swift
typealias ProcessedAudioTimeHandler = @Sendable (CMTime) -> Void

public func TennisAudioHitDetector.detectReport(
    in url: URL,
    onProcessedAudioTime: @escaping ProcessedAudioTimeHandler
) async throws -> TennisAudioDetectionReport
```

The existing no-handler overload remains and delegates with a no-op handler.

- [ ] **Step 1: Add shared synthetic-media test support**

Add a non-product `MavioTennisTestSupport` target in `Package.swift` and make both Audio and VideoClipper test targets depend on it. `TestMediaFactory.makeSilentVideo(duration:includeAudio:)` must use `AVAssetWriter` to create a small black H.264 `.mov` with a silent AAC track when requested. It returns a temporary URL; each calling test registers cleanup with `addTeardownBlock`.

- [ ] **Step 2: Write failing progress and cancellation tests**

Add:

```swift
func testReaderReportsIncreasingPresentationTimes() async throws
func testCancelledReaderThrowsCancellationError() async throws
func testDetectorLegacyOverloadStillCompilesAndReturnsReport() async throws
```

The progress test asserts nondecreasing `CMTime` values and a final value greater than zero. The cancellation test starts a 20-second fixture read, cancels after the first callback, and asserts `CancellationError` rather than `audioReadingFailed`.

- [ ] **Step 3: Run tests to verify RED**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter AssetAudioBufferReaderTests
```

Expected: missing progress overload and cancellation behavior failures.

- [ ] **Step 4: Implement cooperative and immediate cancellation**

Wrap reading in `withTaskCancellationHandler`. Store the active `AVAssetReader` in a lock-protected `@unchecked Sendable` cancellation box. The cancellation handler calls `cancelReading()`. Inside the sample loop call `try Task.checkCancellation()` before conversion and emit the sample presentation time after successful conversion. Map reader status `.cancelled` to `CancellationError`.

- [ ] **Step 5: Thread progress through the detector**

Pass `onProcessedAudioTime` into `AssetAudioBufferReader.readBuffers`. The old `detectHits(in:)` and `detectReport(in:)` methods call the new overload with `{ _ in }` so source compatibility remains intact.

- [ ] **Step 6: Verify focused and full tests**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter AssetAudioBufferReaderTests
swift test --package-path Packages/MavioTennisAnalysis
```

Expected: cancellation is classified correctly and all package tests pass.

- [ ] **Step 7: Commit**

```bash
git add Packages/MavioTennisAnalysis
git commit -m "feat: report cancellable tennis audio progress"
```

### Task 4: Add Midpoint Thumbnails and Stage Checkpoints

**Files:**
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisThumbnailGenerator.swift`
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisAnalysisCheckpointStore.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisThumbnailGeneratorTests.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisAnalysisCheckpointStoreTests.swift`

**Interfaces:**

```swift
protocol TennisThumbnailGenerating: Sendable {
    func generateThumbnail(
        sourceURL: URL,
        timeRange: CMTimeRange,
        destinationURL: URL
    ) async throws
}

struct TennisAnalysisCheckpoint: Codable, Sendable, Equatable {
    let source: SourceIdentity
    let optionsVersion: Int
    let lastCompletedStage: TennisVideoAnalysisStage
    let stagePayload: Data
}

struct SourceIdentity: Codable, Sendable, Equatable {
    let byteCount: Int64
    let modificationTime: Date
}

protocol TennisAnalysisCheckpointing: Sendable {
    func loadCompatible(from url: URL, source: SourceIdentity, optionsVersion: Int) throws -> TennisAnalysisCheckpoint?
    func save(_ checkpoint: TennisAnalysisCheckpoint, to url: URL) throws
    func remove(at url: URL) throws
}
```

- [ ] **Step 1: Write failing midpoint thumbnail tests**

Use a 4-second fixture and request range `1...3`. Assert the generator asks for second 2, writes a non-empty PNG, applies the preferred transform, and removes its temporary file after cancellation. Use an injected image-generation closure to assert the exact midpoint without relying on pixel content.

- [ ] **Step 2: Write failing checkpoint tests**

Cover atomic round-trip, exact rational times, source-size mismatch, modification-time mismatch, options-version mismatch, and removal. Incompatibility must return `nil`, not silently reuse stale payload.

- [ ] **Step 3: Run tests to verify RED**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisThumbnailGeneratorTests|TennisAnalysisCheckpointStoreTests'
```

Expected: missing types and implementations.

- [ ] **Step 4: Implement thumbnail generation**

Use `AVAssetImageGenerator`, set `appliesPreferredTrackTransform = true`, request the range midpoint, encode PNG with ImageIO, write to a sibling temporary URL, then atomically replace the destination. Call `cancelAllCGImageGeneration()` in the cancellation handler and remove temporary output on every failure.

- [ ] **Step 5: Implement checkpoint persistence**

Use private Codable DTOs for `CMTime(value:timescale:)` and ranges. Write JSON with `.atomic`, reject incompatible source/options metadata, and never expose caller-editable stage payload internals outside the package.

- [ ] **Step 6: Verify tests and commit**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisThumbnailGeneratorTests|TennisAnalysisCheckpointStoreTests'
swift test --package-path Packages/MavioTennisAnalysis
git add Packages/MavioTennisAnalysis
git commit -m "feat: checkpoint tennis analysis artifacts"
```

### Task 5: Build the Analysis-Only Facade

**Files:**
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisVideoAssetInspector.swift`
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisVideoAnalyzer.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisVideoAnalyzerTests.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisVideoAnalyzerIntegrationTests.swift`

**Interfaces:**

```swift
public typealias TennisVideoAnalysisProgressHandler =
    @Sendable (TennisVideoAnalysisProgress) -> Void
public typealias TennisVideoAnalysisCommitHandler =
    @Sendable (TennisVideoAnalysisResult) async throws -> Void

public struct TennisVideoAnalyzer: Sendable {
    public init()

    public func analyze(
        sourceURL: URL,
        options: TennisVideoAnalysisOptions = .default,
        checkpointURL: URL,
        artifactDirectoryURL: URL,
        progress: @escaping TennisVideoAnalysisProgressHandler,
        commitResult: @escaping TennisVideoAnalysisCommitHandler
    ) async throws -> TennisVideoAnalysisResult
}
```

Internal protocols `TennisVideoAssetInspecting`, `TennisAudioReportDetecting`, `TennisClipPlanning`, `TennisThumbnailGenerating`, and `TennisAnalysisCheckpointing` receive production and test adapters.

- [ ] **Step 1: Write the analyzer state-machine tests**

Use fakes to cover:

```swift
func testPublishesFiveEqualStagesInOrderAndMonotonically() async throws
func testZeroHitsCommitsSuccessfulEmptyResult() async throws
func testDeduplicatesBeforePlanningAndCountsMemberHits() async throws
func testResumeSkipsCompletedStages() async throws
func testInterruptedDetectionRestartsDetectionStage() async throws
func testCheckpointIsRemovedOnlyAfterCommitSucceeds() async throws
func testAnalysisNeverInvokesVideoExport() async throws
```

The zero-hit expected result has `hits=[]`, `clips=[]`, `keepRanges=[]`, and one removed range covering the source duration.

Add one non-fake integration test using `MavioTennisTestSupport.makeSilentVideo(duration:includeAudio:)`, the packaged Core ML model, and the production analyzer. It must assert a successful empty result, all five real stages in order, and terminal progress 1.0. This test proves that a real analyzed video with no detected shots is not converted into an error. Normally the test deletes its fixture; when `MAVIO_KEEP_SILENT_FIXTURE=1`, copy it to `/tmp/Mavio-silent-zero-hit.mov` for Task 14's simulator import and remove that copy at the end of Task 14.

- [ ] **Step 2: Run tests to verify RED**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisVideoAnalyzerTests|TennisVideoAnalyzerIntegrationTests'
```

Expected: missing facade and dependency seams.

- [ ] **Step 3: Implement stage orchestration**

Implement this exact order:

```text
Preparing video
Detecting ball hits
Creating clips
Generating summary
Finalizing results
```

Preparing advances after source readability/track validation, exact-duration loading, and source-identity/artifact preparation. Detection maps processed audio time to stage fraction. Creating treats planning as one real work unit and each completed thumbnail as one further unit; an empty plan completes immediately. Generating advances through active-range, dead-range, timeline, and review-reduction calculations. Finalizing calls `commitResult`; only a successful commit removes the checkpoint and publishes 100%.

- [ ] **Step 4: Implement result construction**

Assign UUIDs after deduplication, build each clip's member hit IDs from intersecting hit ranges, number clips from 1 in source order, and name thumbnails `clip-%04d.png`. Sum the normalized disjoint keep ranges for `activeDuration`; derive `deadDuration = max(0, originalDuration - activeDuration)` and `reviewReductionFraction = deadDuration / originalDuration`, clamped to `0...1` with zero duration producing 0. The result contains no exported video URL.

- [ ] **Step 5: Implement stage-boundary resume**

Save after every completed stage. Resume only when source identity and options version match. A checkpoint represents the last completed stage; a partially executing stage restarts from its beginning.

- [ ] **Step 6: Verify and commit**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisVideoAnalyzerTests|TennisVideoAnalyzerIntegrationTests'
swift test --package-path Packages/MavioTennisAnalysis
git add Packages/MavioTennisAnalysis
git commit -m "feat: add checkpointable tennis video analyzer"
```

### Task 6: Add the On-Demand Clip Export Facade

**Files:**
- Create: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/TennisClipExporter.swift`
- Modify: `Packages/MavioTennisAnalysis/Sources/MavioVideoClipper/VideoCompositionExporter.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/TennisClipExporterTests.swift`
- Create: `Packages/MavioTennisAnalysis/Tests/MavioVideoClipperTests/VideoCompositionExporterTests.swift`

**Interfaces:**

```swift
public struct TennisClipExporter: Sendable {
    public init()

    public func export(
        sourceURL: URL,
        sourceRanges: [CMTimeRange],
        destinationURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> VideoExportResult
}
```

- [ ] **Step 1: Write failing export-contract tests**

Cover invalid/empty ranges, unsorted ranges, one-range duration, multi-range summed duration, monotonic progress, cancellation during passthrough, cancellation during fallback, and cleanup of every candidate output URL.

- [ ] **Step 2: Run tests to verify RED**

```bash
swift test --package-path Packages/MavioTennisAnalysis \
  --filter 'TennisClipExporterTests|VideoCompositionExporterTests'
```

- [ ] **Step 3: Implement sorted range validation**

Reject empty/nonpositive/out-of-asset ranges, then sort by source start before composition insertion. A one-range call and multi-range call use the same implementation.

- [ ] **Step 4: Implement real export progress and cancellation**

Poll `AVAssetExportSession.progress` while exporting and emit nondecreasing values. Wrap export in a task cancellation handler that calls `cancelExport()`. Map `.cancelled` to `CancellationError`, never run fallback after cancellation, and remove passthrough, fallback, and requested candidate files before returning an error.

- [ ] **Step 5: Verify the package and iOS package build**

```bash
swift test --package-path Packages/MavioTennisAnalysis
cd Packages/MavioTennisAnalysis
xcodebuild -scheme MavioVideoClipper \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/MavioTennisAnalysis-derived build
```

Expected: all package tests pass and `BUILD SUCCEEDED`.

- [ ] **Step 6: Commit**

```bash
git add Packages/MavioTennisAnalysis
git commit -m "feat: export tennis clips on demand"
```

---

## Phase 2: User-Owned Sessions, Import, and Upload

### Task 7: Add Stable User Identity and the User-Scoped Session Store

**Files:**
- Modify: `Mavio/Domain/UserCore.swift`
- Create: `Mavio/Domain/PersistedMediaTime.swift`
- Create: `Mavio/Domain/AnalysisSession.swift`
- Create: `Mavio/Features/Analysis/DebugUserBootstrap.swift`
- Create: `Mavio/Features/Analysis/AnalysisSessionStore.swift`
- Create: `MavioTests/AnalysisSessionStoreTests.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

**Interfaces:**

```swift
struct UserSessionIdentity: Equatable, Sendable {
    let userID: String
    let generation: UInt64
}

extension UserCore {
    func currentUser() -> User?
    func currentIdentity() -> UserSessionIdentity?
}

struct PersistedMediaTime: Codable, Equatable, Sendable {
    let value: Int64
    let timescale: Int32
    init(_ time: CMTime)
    var cmTime: CMTime { get }
}

struct PersistedMediaTimeRange: Codable, Equatable, Sendable {
    let start: PersistedMediaTime
    let duration: PersistedMediaTime
    init(_ range: CMTimeRange)
    var cmTimeRange: CMTimeRange { get }
}

actor AnalysisSessionStore {
    init(rootURL: URL? = nil, fileManager: FileManager = .default)
    func create(_ session: AnalysisSession) throws
    func load(id: UUID, ownerUserID: String) throws -> AnalysisSession
    func list(ownerUserID: String) throws -> [AnalysisSession]
    func save(_ session: AnalysisSession, expectedOwnerUserID: String) throws
    func delete(id: UUID, ownerUserID: String) throws
    func deleteAll(ownerUserID: String) throws
    func paths(id: UUID, ownerUserID: String) throws -> AnalysisSessionPaths
}
```

- [ ] **Step 1: Write failing identity and rational-time tests**

Add tests proving `currentIdentity` includes `User.id` and the current generation, `clearSession` removes it, and `PersistedMediaTime` preserves nontrivial values such as `1001/30000` exactly.

- [ ] **Step 2: Write failing store isolation tests**

Cover SHA-256 user scope, owner manifest validation, cross-user load/save/delete rejection, atomic round-trip, backup exclusion, exact file protection, stable sorting, logout retention, and account deletion.

- [ ] **Step 3: Write failing debug bootstrap tests**

Under `#if DEBUG`, assert only a trimmed non-empty `MAVIO_DEBUG_USER_ID` yields `User(id:)`. Missing/blank values return nil. Keep the entire bootstrap type inside `#if DEBUG` so Release cannot reference it.

- [ ] **Step 4: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-session-store \
  -only-testing:MavioTests/AnalysisSessionStoreTests
```

- [ ] **Step 5: Implement the models and store**

Use `SHA256.hash(data: Data(userID.utf8))` as the lowercase path scope. Persist `analysis.json` with `Data.write(options: .atomic)`. Set backup exclusion and `FileProtectionType.completeUntilFirstUserAuthentication` on the Session directory and files. Validate both requested owner and manifest owner on every operation.

- [ ] **Step 6: Add current-user access without changing token-generation semantics**

Return the private `user` and combine it with the existing generation. Do not increment generation in `update(user:)`; identity comparison already includes both user ID and token generation, and existing auth tests depend on token-generation behavior.

- [ ] **Step 7: Verify all app tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-session-store
git add Mavio/Domain Mavio/Features/Analysis/DebugUserBootstrap.swift \
  Mavio/Features/Analysis/AnalysisSessionStore.swift \
  MavioTests/AnalysisSessionStoreTests.swift MavioTests/NetworkWiringTests.swift
git commit -m "feat: persist user-owned analysis sessions"
```

### Task 8: Import One Photos Video with Observable iCloud Progress

**Files:**
- Create: `Mavio/Features/Analysis/ImportedVideo.swift`
- Create: `Mavio/Features/Analysis/PhotoVideoImporter.swift`
- Create: `Mavio/Features/Analysis/VideoPickerView.swift`
- Create: `Mavio/Features/Analysis/AnalysisSessionCardThumbnail.swift`
- Create: `MavioTests/PhotoVideoImporterTests.swift`
- Modify: `Mavio/Info-Debug.plist`
- Modify: `Mavio.xcodeproj/project.pbxproj`

**Interfaces:**

```swift
struct ImportedVideo: Transferable, Sendable {
    let temporaryURL: URL
    static var transferRepresentation: some TransferRepresentation { get }
}

@MainActor
@Observable
final class PhotoVideoImporter {
    private(set) var fractionCompleted: Double = 0
    private(set) var isImporting = false
    func importVideo(from item: PhotosPickerItem) async throws -> URL
    func cancel()
}
```

- [ ] **Step 1: Write failing transfer and Progress-bridge tests**

Inject a `PhotoItemLoading` adapter whose completion API returns `Progress`. Assert the importer observes `fractionCompleted`, copies the transient received file before the transfer closure returns, maps `Progress.cancel()` to `CancellationError`, and removes its temporary copy on failure.

- [ ] **Step 2: Write failing metadata and title tests**

Cover 1-second thumbnail time with 0 fallback, preferred transform, selection-time fallback, and exact daypart boundaries: 05:00, 12:00, 17:00, and 22:00.

- [ ] **Step 3: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-photo-import \
  -only-testing:MavioTests/PhotoVideoImporterTests
```

- [ ] **Step 4: Implement the transfer representation**

Use `FileRepresentation(importedContentType: .movie)` and copy `ReceivedTransferredFile.file` to an App-owned temporary URL inside the importing closure. Use `PhotosPickerItem.loadTransferable(type:completionHandler:)`, retain its returned `Progress`, and observe `fractionCompleted`. `cancel()` calls `Progress.cancel()`.

- [ ] **Step 5: Implement the inline picker wrapper**

Use one optional `PhotosPickerItem`, `.videos`, `.current` encoding, and `.photosPickerStyle(.inline)`. Keep the approved Mavio 54-point navigation wrapper and 20-point `icon_nav_back`; the system picker body remains system-owned.

- [ ] **Step 6: Add privacy descriptions**

Add these exact strings to Debug plist and Release generated Info build settings:

```text
NSPhotoLibraryUsageDescription = Mavio needs access to select tennis videos for on-device analysis.
NSPhotoLibraryAddUsageDescription = Mavio saves the clips you export to your photo library.
INFOPLIST_KEY_NSPhotoLibraryUsageDescription = Mavio needs access to select tennis videos for on-device analysis.
INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription = Mavio saves the clips you export to your photo library.
```

- [ ] **Step 7: Implement disk and source preparation rules**

After transfer, compare `volumeAvailableCapacityForImportantUsage` to the downloaded source byte count. Before export, the later export coordinator performs the same check using source byte count as the temporary-output budget. Preserve the original encoding and extension; do not transcode import. Once `AnalysisSessionStore` has atomically copied the source into its owner-scoped directory, remove the importer temporary copy on success; also remove it on cancellation or failure.

- [ ] **Step 8: Verify and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-photo-import \
  -only-testing:MavioTests/PhotoVideoImporterTests
git add Mavio/Features/Analysis MavioTests/PhotoVideoImporterTests.swift \
  Mavio/Info-Debug.plist Mavio.xcodeproj/project.pbxproj
git commit -m "feat: import local videos from Photos"
```

### Task 9: Coordinate Analysis, Home Sessions, Navigation, and Lifecycle

**Files:**
- Create: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Create: `Mavio/Features/Analysis/HomeAnalysisFlow.swift`
- Create: `MavioTests/AnalysisSessionCoordinatorTests.swift`
- Modify: `Mavio/App/ContentView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/App/HomeView.swift`
- Modify: `Mavio/App/MavioApp.swift`

**Interfaces:**

```swift
enum HomeRoute: Hashable {
    case videoPicker
    case analysis(UUID)
    case clips(UUID)
}

@MainActor
@Observable
final class AnalysisSessionCoordinator {
    private(set) var sessions: [AnalysisSession] = []
    func reload() async
    func createSession(from importedURL: URL, captureDate: Date?) async throws -> UUID
    func startAnalysis(sessionID: UUID) async
    func resumeAnalysis(sessionID: UUID) async
    func pauseForBackground() async
    func pauseForLogout() async
    func deleteAccountData(userID: String) async throws
}

@MainActor
@Observable
final class HomeAnalysisFlow {
    var path: [HomeRoute] = []
    func showPicker()
    func showAnalysis(_ id: UUID)
    func showClips(_ id: UUID)
    func showHome()
}
```

- [ ] **Step 1: Write failing coordinator tests with fake package adapters**

Cover current-user requirement, immutable captured identity, cross-generation commit rejection, progress persistence, empty success staying on Upload, non-empty success route event, back-to-Home continuing analysis, logout checkpoint, and same-user resume.

- [ ] **Step 2: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-analysis-coordinator \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests
```

- [ ] **Step 3: Implement package-to-persisted-result mapping**

Make `MavioApp`/`ContentView` own one scene-lifetime coordinator and inject it into Home, Upload, and Clips; navigation destinations must never own the analysis task. Map every package `CMTime` through `PersistedMediaTime`, copy generated thumbnails into the Session thumbnail directory, retain deduplicated hit membership, and commit with `AnalysisSessionStore.save` only after re-reading `UserCore.currentIdentity()` and matching the captured identity.

- [ ] **Step 4: Replace Home mock sessions**

Delete `HomeSession.mockSessions`. Render coordinator Sessions, use real thumbnail files, and route analyzing/empty-complete Sessions to Upload and non-empty complete Sessions to Clips. Preserve the existing footer-spacing behavior.

- [ ] **Step 5: Add path-owned navigation and tab-bar hiding**

Own the Home `NavigationStack(path:)` in `MainTabView`. Hide the custom tab bar whenever the Home path is non-empty. Replacing picker with Upload sets `path = [.analysis(id)]`; non-empty completion appends `.clips(id)`.

- [ ] **Step 6: Bootstrap debug identity explicitly**

In `MavioApp` startup, inside `#if DEBUG`, call `DebugUserBootstrap` only when `MAVIO_DEBUG_USER_ID` exists. Do not create a default identity. Production uses the user loaded by real auth.

- [ ] **Step 7: Wire scene phase and logout**

On background, ask the coordinator to persist the last completed checkpoint and cancel the active stage before background expiration. On Profile logout, call `pauseForLogout()` before `UserCore.clearSession()` and returning to auth. Do not delete the user's Session directory.

- [ ] **Step 8: Verify and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-analysis-coordinator \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests
git add Mavio/App Mavio/Features/Analysis MavioTests/AnalysisSessionCoordinatorTests.swift
git commit -m "feat: coordinate local tennis analysis sessions"
```

### Task 10: Render the Real Upload Analysis Page

**Files:**
- Create: `Mavio/Features/Analysis/UploadAnalysisView.swift`
- Create: `Mavio/Features/Analysis/AnalysisProgressRing.swift`
- Create: `Mavio/Features/Analysis/AnalysisStageList.swift`
- Create: `Mavio/Features/Analysis/AnalysisSessionCard.swift`
- Create: `Mavio/Features/Analysis/BlockingProgressHUD.swift`
- Modify: `Mavio/Design/MavioUI.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: one persisted `AnalysisSession` plus coordinator commands.
- Produces: approved Upload page for importing, analyzing, completed-empty, completed-with-clips, and actual failure Alert states.

- [ ] **Step 1: Add failing design-contract tests**

Extend `MavioUITests` to assert the approved Upload metrics, copy, asset names, equal stage order, ring dimensions, card dimensions, and zero-result labels. Add tests for overall percent formatting from persisted real progress.

- [ ] **Step 2: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-upload-ui \
  -only-testing:MavioTests/MavioUITests
```

- [ ] **Step 3: Implement the approved fixed-format components**

Use the already confirmed values: 54-point safe-area navigation, 62-point Session card, 210-point ring with 12-point strokes, 82-point equal stat cards with a 13-point gap, and a 212-point stages card. Keep every fixed-format control dimension stable under dynamic state.

- [ ] **Step 4: Bind only persisted real state**

The ring, stage icons, hit count, clip count, spinner/file-ready state, and Alerts read from the coordinator/Session. Do not add preview constants. A later confirmed visual correction requires a completed non-empty Session to remain visibly at 100% for exactly 600ms before guarded navigation to Clips; zero result remains on this page at 100%.

- [ ] **Step 5: Implement navigation behavior**

The back icon calls `flow.showHome()` without cancellation. A completed non-empty Session routes once to Clips. Retry actual errors through the coordinator checkpoint; Cancel dismisses only the Alert. Zero results never show an Alert.

- [ ] **Step 6: Verify simulator rendering and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-upload-ui
git add Mavio/Features/Analysis Mavio/Design/MavioUI.swift MavioTests/MavioUITests.swift
git commit -m "feat: render real upload analysis progress"
```

---

## Phase 3: Clips Playback, Selection, and Export

### Task 11: Add Clips Assets and the Bounded Player Controller

**Files:**
- Create: `Mavio/Assets.xcassets/icon_clip_play.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_watch_original.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_clip_download.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_clip_stitch.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_clip_delete.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_clip_select.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_clip_selected.imageset/**`
- Create: `Mavio/Assets.xcassets/icon_clip_empty_video.imageset/**`
- Create: `Mavio/Features/Clips/ClipPlaybackController.swift`
- Create: `Mavio/Features/Clips/ClipPlayerSurface.swift`
- Create: `MavioTests/ClipPlaybackControllerTests.swift`
- Modify: `Mavio/Design/MavioUI.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Interfaces:**

```swift
@MainActor
protocol ClipPlayerEngine: AnyObject {
    var currentTime: CMTime { get }
    func replaceCurrentItem(with item: AVPlayerItem?)
    func play()
    func pause()
    func seek(to time: CMTime, completion: @escaping (Bool) -> Void)
    func addBoundaryObserver(at time: CMTime, handler: @escaping () -> Void) -> Any
    func addPeriodicObserver(handler: @escaping (CMTime) -> Void) -> Any
    func removeTimeObserver(_ token: Any)
}

@MainActor
@Observable
final class ClipPlaybackController {
    private(set) var selectedRange: CMTimeRange?
    private(set) var currentTime: CMTime = .zero
    private(set) var isPlaying = false
    func load(sourceURL: URL)
    func select(range: CMTimeRange, autoplay: Bool)
    func togglePlayback()
    func beginScrubbing()
    func scrub(to fraction: Double)
    func endScrubbing()
    func watchOriginal()
    func restoreSelectedClip()
    func clearResource()
}
```

- [ ] **Step 1: Acquire and name the iOS asset sets**

Use the Lanhu Clips and multi-select design sources from the approved spec. Export iOS @1x/@2x/@3x, inspect each source visually, and map by semantic role to the exact names above. Reuse existing `icon_nav_back`. Do not use remote URLs or SF Symbols. If Lanhu exposes SVG only, rasterize that exported vector at the three iOS scales without redrawing it.

- [ ] **Step 2: Add failing asset-bundle tests**

Add all new names to `MavioUI.Assets`, `designAssetNames`, and `testDesignAssetsAreNamedForReuse`. Run `MavioUITests` and confirm it fails until every imageset is complete.

- [ ] **Step 3: Write failing player state-machine tests**

With a fake `ClipPlayerEngine`, cover initial paused selection, row-tap autoplay, range-clamped scrub, pre-drag playback restoration, boundary pause plus rewind, no next-clip autoplay, full-original start at zero, selected-position restoration, and final-clip `clearResource()`.

- [ ] **Step 4: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-clip-player \
  -only-testing:MavioTests/ClipPlaybackControllerTests
```

- [ ] **Step 5: Implement the AVPlayer adapter and surface**

Use an `AVPlayerLayer`-backed `UIViewRepresentable`. Register one boundary observer for the selected end and one periodic observer for UI time. At the boundary: pause, seek to the selected start with zero tolerance, then publish the paused start state. Remove observers on range change and deinit.

- [ ] **Step 6: Verify and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-clip-player \
  -only-testing:MavioTests/ClipPlaybackControllerTests \
  -only-testing:MavioTests/MavioUITests
git add Mavio/Assets.xcassets Mavio/Features/Clips \
  Mavio/Design/MavioUI.swift MavioTests
git commit -m "feat: add bounded tennis clip playback"
```

### Task 12: Build Clips State and the Lanhu Clips Page

**Files:**
- Create: `Mavio/Features/Clips/ClipsFeatureModel.swift`
- Create: `Mavio/Features/Clips/ClipsView.swift`
- Create: `Mavio/Features/Clips/ClipsTimelineView.swift`
- Create: `Mavio/Features/Clips/ClipPlayerCard.swift`
- Create: `Mavio/Features/Clips/ClipRow.swift`
- Create: `Mavio/Features/Clips/ClipSelectionSummaryView.swift`
- Create: `MavioTests/ClipsFeatureModelTests.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Interfaces:**

```swift
enum ClipsMode: Equatable {
    case review
    case selecting
}

@MainActor
@Observable
final class ClipsFeatureModel {
    private(set) var session: AnalysisSession
    private(set) var mode: ClipsMode = .review
    private(set) var selectedClipID: UUID?
    private(set) var selectedIDs: Set<UUID> = []
    var canStitch: Bool { selectedIDs.count >= 2 }
    func tapClip(_ id: UUID)
    func enterSelection()
    func toggleSelection(_ id: UUID)
    func selectAll()
    func deselectAll()
    func cancelSelection()
    func applyDeletedClipIDs(_ ids: Set<UUID>) async throws
}
```

- [ ] **Step 1: Write failing feature-state tests**

Cover first-clip default, no entry autoplay, normal-row autoplay command, selection-row toggle without playback, Select all/Deselect all, stitch disabled below two, Cancel restoring prior clip and paused position, deleting current selecting next then previous, and deleting the final clip producing the empty resource state without navigation.

- [ ] **Step 2: Add failing design metric and copy tests**

Before writing this test, verify that the design spec contains the user's explicit parameter table for every Clips state and that no entry is marked unknown. Copy those confirmed point values directly into `ClipsView.Metrics` and `Copy`; do not scale, normalize, infer, or calculate a missing layout parameter from the screenshot. Assert exact values for segmented control, top summary, timeline, player card, list header, list rows, typography, colors, selected border, and `No clips available`.

- [ ] **Step 3: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-clips-ui \
  -only-testing:MavioTests/ClipsFeatureModelTests \
  -only-testing:MavioTests/MavioUITests
```

- [ ] **Step 4: Implement normal review mode**

Render the disabled Clips/Summary segmented control, Your clips duration and review reduction, Watch original, active/dead source timeline, selected player card, and source-ordered clip list. Row timestamps are absolute source times; durations and shot counts come from persisted real data.

- [ ] **Step 5: Implement selection mode**

Replace playback content with the selected-summary design, show selected thumbnails, and expose download/stitch/delete actions. The full 62 x 46 thumbnail is an independent playback target that opens the single-clip overlay; every other row region toggles selection. Disable all actions at zero selection and stitch below two selections.

- [ ] **Step 6: Implement the empty effective-clips state**

After final deletion, remain on Clips. Use the approved black player area, `icon_clip_empty_video`, and `No clips available`; hide play, time, and progress controls. Keep original source and detected-hit records.

- [ ] **Step 7: Verify and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-clips-ui \
  -only-testing:MavioTests/ClipsFeatureModelTests \
  -only-testing:MavioTests/MavioUITests
git add Mavio/Features/Clips Mavio/App/MainTabView.swift MavioTests
git commit -m "feat: build tennis clips results page"
```

### Task 13: Add Photos Save, Download, Stitch, and Delete Commands

**Files:**
- Create: `Mavio/Features/Clips/PhotoLibrarySaver.swift`
- Create: `Mavio/Features/Clips/ClipExportCoordinator.swift`
- Create: `MavioTests/ClipExportCoordinatorTests.swift`
- Modify: `Mavio/Features/Clips/ClipsFeatureModel.swift`
- Modify: `Mavio/Features/Clips/ClipsView.swift`

**Interfaces:**

```swift
protocol PhotoLibrarySaving: Sendable {
    func saveVideo(at url: URL) async throws
}

actor ClipExportCoordinator {
    func download(
        clipIDs: [UUID],
        sessionID: UUID,
        owner: UserSessionIdentity,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws

    func stitch(
        clipIDs: [UUID],
        sessionID: UUID,
        owner: UserSessionIdentity,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws

    func cancel()
}
```

- [ ] **Step 1: Write failing export coordinator tests**

Cover one file per downloaded clip, discrete batch progress `completed / total` after each item reaches a terminal state, cache reuse, chronological stitch ordering independent of selection order, stitch rejection below two, one Photos save for stitch, temporary stitched-file deletion after save, cancellation cleanup, permission failure, partial download success, and selection retention after failure.

- [ ] **Step 2: Write failing deletion transaction tests**

Assert deletion processes source-ordered clips sequentially, allows partial success, removes only successfully deleted effective clip records plus their thumbnails and cached exports, preserves source and hit records, recalculates active/dead/review/timeline values after each success, and never calls the analyzer.

- [ ] **Step 3: Run tests to verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-clip-export \
  -only-testing:MavioTests/ClipExportCoordinatorTests
```

- [ ] **Step 4: Implement Photos save and permissions**

Request `.readWrite` authorization, then use `PHPhotoLibrary.performChanges` with `PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL:)`. Treat denied/restricted access as an actual export error shown by the shared in-app dialog.

- [ ] **Step 5: Implement download, stitch, and completion feedback**

For a normal review download, pass only `selectedClipID`. For a multi-select download, call `TennisClipExporter` once per selected source range, cache successful files, continue after individual failures, and advance batch progress only when each item reaches a terminal state. For stitch, sort ranges by source start and call the exporter once. Preflight temporary capacity against source byte count. Cancel cancels the active task and exporter. Keep the operation state needed by the future shared HUD/toast system, but do not render unconfirmed feedback visuals in this batch. Preserve the current multi-selection after failure and use the approved shared dialog or existing actionable feedback path for recovery.

- [ ] **Step 6: Implement partial sequential deletion and derived metrics**

Delete selected clips sequentially in source order. For each clip, build and atomically persist the next Session value before removing that clip's orphaned thumbnail/cache files; continue with later clips when one clip fails. Keep failed clips selected and visible. After every successful removal, recompute active ranges from remaining clips; dead ranges are their complement in original duration.

- [ ] **Step 7: Verify and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-clip-export \
  -only-testing:MavioTests/ClipExportCoordinatorTests
git add Mavio/Features/Clips MavioTests/ClipExportCoordinatorTests.swift
git commit -m "feat: export and manage tennis clips"
```

### Task 14: End-to-End Verification and Visual Audit

**Files:**
- Modify only when verification exposes a requirement violation in files owned by Tasks 1-13.
- Create no repository-local generated screenshots, videos, DerivedData, or test output.

**Interfaces:**
- Consumes: all prior tasks.
- Produces: verified package, simulator app, real zero-result path, real non-empty path, and device-only Photos/background evidence.

- [ ] **Step 1: Run the full package gate**

```bash
swift test --package-path Packages/MavioTennisAnalysis
cd Packages/MavioTennisAnalysis
xcodebuild -scheme MavioVideoClipper \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/MavioTennisAnalysis-final build
cd ../..
```

Expected: every test passes and the iOS package build succeeds.

- [ ] **Step 2: Run the full app test gate**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/Mavio-analysis-final
```

Expected: all network, design, Session, import, coordinator, playback, Clips, and export tests pass.

- [ ] **Step 3: Build Release to prove debug identity is absent**

```bash
xcodebuild build -project Mavio.xcodeproj -scheme Mavio \
  -configuration Release \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/Mavio-analysis-release
```

Expected: `BUILD SUCCEEDED`. Search the built source/symbol inputs and confirm `MAVIO_DEBUG_USER_ID` is not referenced by Release app code.

Run:

```bash
if strings /tmp/Mavio-analysis-release/Build/Products/Release-iphonesimulator/Mavio.app/Mavio \
  | rg -q 'MAVIO_DEBUG_USER_ID'; then
  echo 'debug identity leaked into Release' >&2
  exit 1
fi
```

Expected: exit 0 with no output.

- [ ] **Step 4: Verify the synthetic empty success path**

Generate and seed the exact fixture, then launch Debug with `MAVIO_DEBUG_USER_ID=mavio-ui-test-user`:

```bash
MAVIO_KEEP_SILENT_FIXTURE=1 swift test \
  --package-path Packages/MavioTennisAnalysis \
  --filter TennisVideoAnalyzerIntegrationTests
xcrun simctl addmedia 53A7EADB-933B-439D-94E5-E2B24A3905CF \
  /tmp/Mavio-silent-zero-hit.mov
```

Import that video through the picker and verify all five stages reach 100%, Ball hits is 0, Clips is 0, no Alert appears, and navigation remains on Upload. Remove `/tmp/Mavio-silent-zero-hit.mov` after the screenshot audit.

- [ ] **Step 5: Verify a representative real tennis video**

On a real iPhone, select an iCloud-backed tennis video and verify import progress/cancel, real hit deduplication, real clip ranges, thumbnails, background checkpoint/resume, Clips navigation, range-bounded playback, rewind-at-end, separate download, ordered stitch, Photos saves, and deletion behavior.

- [ ] **Step 6: Perform the visual fidelity audit**

Use an iPhone 13 mini simulator as the exact 375 x 812 design baseline and the existing iPhone 17 Pro simulator as the wider responsive check. Capture Upload in-progress, Upload completed-empty, Clips review, Clips selecting, and Clips empty-resource states on the 375-point baseline, then repeat the overlap/cropping audit on iPhone 17 Pro. Compare each visible size, spacing, font, color, gradient, clipping rule, and local asset against the Lanhu annotations and the approved spec. Correct every non-platform adaptation.

- [ ] **Step 7: Inspect repository hygiene**

```bash
git status --short
find . -type d \( -name '.build' -o -name 'DerivedData' \) -prune -print
rg -n 'lanhuapp|lanhu-oss|alipic' Mavio Packages/MavioTennisAnalysis
```

Expected: only intentional source changes remain, no generated build directories were added, and no remote Lanhu URL exists in production source or assets.

- [ ] **Step 8: Commit any verification-only corrections**

Stage corrections according to the subsystem that failed; never use a catch-all repository add:

```bash
# Package-only correction:
git add Packages/MavioTennisAnalysis

# Upload/session correction (run instead when these are the corrected files):
git add Mavio/Domain Mavio/Features/Analysis Mavio/App \
  Mavio/Design/MavioUI.swift Mavio/Info-Debug.plist \
  MavioTests/AnalysisSessionStoreTests.swift \
  MavioTests/AnalysisSessionCoordinatorTests.swift \
  MavioTests/PhotoVideoImporterTests.swift MavioTests/MavioUITests.swift

# Clips correction (run instead when these are the corrected files):
git add Mavio/Features/Clips Mavio/Assets.xcassets \
  Mavio/Design/MavioUI.swift MavioTests/ClipPlaybackControllerTests.swift \
  MavioTests/ClipsFeatureModelTests.swift \
  MavioTests/ClipExportCoordinatorTests.swift MavioTests/MavioUITests.swift

git diff --cached --check
git commit -m "fix: align local tennis analysis flow"
```

Use only the applicable block, inspect `git diff --cached` before committing, and skip this commit when verification required no corrections.

## Execution Order and Review Gates

1. Complete Phase 0 before touching implementation so existing approved work is preserved separately.
2. Complete Phase 1 and require a package API/code-quality review before App integration.
3. Complete Phase 2 and require a spec-compliance review of ownership, progress, navigation, and zero-result behavior.
4. Complete Phase 3 and require both a spec-compliance review and a general code-quality review.
5. Run Task 14 only after all prior focused tests are green.
6. Never combine unrelated existing worktree files into these commits.
