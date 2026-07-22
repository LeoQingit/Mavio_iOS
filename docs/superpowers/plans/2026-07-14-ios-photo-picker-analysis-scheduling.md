# iOS Custom Album, Upload State, and Session Scheduling Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the obsolete system Photos handoff with the approved custom Album, persist provisional PhotoKit-backed Sessions, show acquisition/preparation/analysis entirely on Upload a video, and enforce one user-scoped LIFO-priority execution slot.

**Architecture:** Keep `AnalysisSessionCoordinator` as the `@MainActor` observable facade. Put PhotoKit behind a typed service, source transfer/validation behind a preparation service, and task-token/priority ownership in an `AnalysisExecutionScheduler` actor; persist only safe Session state and checkpoints, never the process-local priority stack. Drive Album and Upload from testable state/presentation models while retaining the existing Upload geometry.

**Tech Stack:** Swift 6, SwiftUI, Observation, PhotoKit, AVFoundation, Swift concurrency actors, XCTest, iOS 17+, existing `MavioVideoClipper`.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens` on `codex/ui-design-tokens`; preserve unrelated dirty changes.
- The authority is `docs/superpowers/specs/2026-07-14-ios-photo-picker-analysis-scheduling-feedback-design.md`.
- Do not add dependencies or alter unrelated Upload, Clips, Summary, tab-bar, or profile geometry.
- Album is PhotoKit video-only, three edge-to-edge square columns, single-selection, and direct Album-to-Upload navigation.
- Delete or permanently disconnect `VideoPickerView.importProgress`; no HUD, toast, scrim, percentage, or Cancel may appear between Album and Upload.
- One unfinished Session executes at a time. Priority is process-local LIFO; no persisted or visible queued state.
- Foregrounding, cold launch, and login never auto-resume. Entering a paused Session resumes; entering a failed Session waits for Retry.
- Validate immutable owner ID, Session ID, active task token, and current identity before every asynchronous user-visible commit.
- Use truthful progress only. Five stages are equal 20% shares; floor displayed percentages; retain the 600ms completion hold.
- Zero clips is success and remains on Upload. Completed nonempty Sessions enter Clips.
- Use only approved local scale sets and semantic names; do not retain Lanhu URLs.
- Before every commit, inspect `git diff --cached`; stage only this plan's hunks and never absorb unrelated pre-existing worktree changes.

---

## File Map

**Create**

- `Mavio/Features/Analysis/PhotoLibraryVideoService.swift`: PhotoKit authorization, video query, thumbnail, availability probe, changes, and source request.
- `Mavio/Features/Analysis/AlbumPickerModel.swift`: selection, permission return, ordering, cache, and submit deduplication.
- `Mavio/Features/Analysis/VideoSourcePreparationService.swift`: acquisition, byte copy, validation, cleanup, and atomic installation input.
- `Mavio/Features/Analysis/AnalysisExecutionScheduler.swift`: one-slot LIFO priority and task-token state machine.
- `Mavio/Features/Analysis/AnalysisProgressPresentation.swift`: pure Upload/Home status, stage, count, and percentage mapping.
- Tests: matching files under `MavioTests/`.

**Modify**

- `Mavio/Domain/AnalysisSession.swift`, `AnalysisSessionStore.swift`, `AnalysisSessionCoordinator.swift`.
- `VideoPickerView.swift`, `UploadAnalysisView.swift`, `AnalysisSessionCard.swift`, `AnalysisProgressRing.swift`, `AnalysisStageList.swift`.
- `HomeAnalysisFlow.swift`, `HomeView.swift`, `MainTabView.swift`, `MavioUI.swift`, `MavioUITests.swift`.
- Remove `PhotoVideoImporter.swift` and `ImportedVideo.swift` only after all old callers are gone.

### Task 1: Persist Resumable Session State and Migrate Old Manifests

**Files:**
- Modify: `Mavio/Domain/AnalysisSession.swift`
- Test: `MavioTests/AnalysisSessionStoreTests.swift`

**Interfaces:**
- Produces: `AnalysisSessionState`, `AnalysisPhase`, `AnalysisFailureKind`, `AnalysisSourceAvailability`, and optional persisted source fields.
- Consumes: existing stage name, source filename, progress, counts, clips, and owner.

- [ ] **Step 1: Write the failing migration tests**

```swift
func testLegacyActiveStatesDecodePausedWithoutLosingPhase() throws {
    for rawState in ["preparing", "analyzing"] {
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(makeSession(owner: "legacy")))
                as? [String: Any]
        )
        object["state"] = rawState
        object["stageName"] = "Creating clips"
        ["phase", "failureKind", "sourceAvailability", "sourceAssetIdentifier"]
            .forEach { object.removeValue(forKey: $0) }
        let decoded = try JSONDecoder().decode(
            AnalysisSession.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertEqual(decoded.state, .paused)
        XCTAssertEqual(decoded.resolvedPhase, .creatingClips)
        XCTAssertEqual(decoded.resolvedSourceAvailability, .localFile)
    }
}

func testLegacyCompletedSessionRetainsOutputs() throws {
    var session = makeSession(owner: "legacy")
    session.state = .completed
    session.detectedHitCount = 7
    session.detectedClipCount = 3
    let decoded = try JSONDecoder().decode(
        AnalysisSession.self,
        from: JSONEncoder().encode(session)
    )
    XCTAssertEqual(decoded.state, .completed)
    XCTAssertEqual(decoded.detectedHitCount, 7)
    XCTAssertEqual(decoded.detectedClipCount, 3)
}
```

- [ ] **Step 2: Run the focused test and verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AnalysisSessionStoreTests CODE_SIGNING_ALLOWED=NO
```

Expected: compile failure for `.paused`, `resolvedPhase`, and source resolution.

- [ ] **Step 3: Add the exact domain values**

```swift
enum AnalysisSessionState: String, Codable, Sendable {
    case active, paused, failed, completed

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        switch try container.decode(String.self) {
        case "active": self = .active
        case "paused", "preparing", "analyzing": self = .paused
        case "failed": self = .failed
        case "completed": self = .completed
        case let raw:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown analysis session state: \(raw)"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum AnalysisPhase: String, Codable, CaseIterable, Sendable {
    case downloadingSource, preparingVideo, detectingBallHits
    case creatingClips, generatingSummary, finalizingResults

    var baseFraction: Double {
        switch self {
        case .downloadingSource, .preparingVideo: 0
        case .detectingBallHits: 0.20
        case .creatingClips: 0.40
        case .generatingSummary: 0.60
        case .finalizingResults: 0.80
        }
    }

    init(legacyStageName: String) {
        let value = legacyStageName.lowercased()
        if value.contains("detecting") { self = .detectingBallHits }
        else if value.contains("creating") { self = .creatingClips }
        else if value.contains("summary") { self = .generatingSummary }
        else if value.contains("finalizing") { self = .finalizingResults }
        else { self = .preparingVideo }
    }
}

enum AnalysisFailureKind: String, Codable, Sendable { case download, preparing, analysis }
enum AnalysisSourceAvailability: String, Codable, Sendable { case photoAsset, localFile }
```

Add optional fields `phase`, `failureKind`, `sourceAvailability`, and `sourceAssetIdentifier`. Optional fields preserve synthesized decoding. The scheduler task token is deliberately process-local and must not be encoded in `AnalysisSession`. Add:

```swift
var resolvedPhase: AnalysisPhase { phase ?? .init(legacyStageName: stageName) }
var resolvedSourceAvailability: AnalysisSourceAvailability {
    sourceAvailability ?? (sourceAssetIdentifier == nil ? .localFile : .photoAsset)
}
```

Update every in-repo `AnalysisSession(...)` initializer explicitly: provisional Sessions use `.paused/.preparingVideo/.photoAsset`; existing local fixtures use `.paused/.preparingVideo/.localFile`.

- [ ] **Step 4: Run tests and build-for-testing**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AnalysisSessionStoreTests CODE_SIGNING_ALLOWED=NO
xcodebuild -project Mavio.xcodeproj -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' build-for-testing CODE_SIGNING_ALLOWED=NO
```

Expected: both succeed and old manifests retain media/output.

- [ ] **Step 5: Commit**

```bash
git add Mavio/Domain/AnalysisSession.swift MavioTests
git commit -m "feat(ios): persist resumable analysis state"
```

### Task 2: Create Provisional Sessions and Install Sources Atomically

**Files:**
- Modify: `Mavio/Features/Analysis/AnalysisSessionStore.swift`
- Test: `MavioTests/AnalysisSessionStoreTests.swift`

**Interfaces:**
- Produces: `createProvisional(_:)` and `installSource(_:for:expectedOwnerUserID:)`.
- Consumes: owner-scoped `AnalysisSession` and existing `AnalysisSessionPaths`.

- [ ] **Step 1: Add failing tests**

```swift
func testProvisionalSessionExistsBeforeSource() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = AnalysisSessionStore(rootURL: root)
    var session = makeSession(owner: "user-a")
    session.sourceAvailability = .photoAsset
    session.sourceAssetIdentifier = "photo-id"
    let paths = try await store.createProvisional(session)
    XCTAssertTrue(FileManager.default.fileExists(atPath: paths.manifest.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path))
}

func testSourceInstallLeavesNoPartialFile() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let store = AnalysisSessionStore(rootURL: root)
    let session = makeSession(owner: "user-a")
    let paths = try await store.createProvisional(session)
    let incoming = root.appendingPathComponent("incoming.mov")
    try Data([1, 2, 3]).write(to: incoming)
    try await store.installSource(incoming, for: session, expectedOwnerUserID: "user-a")
    XCTAssertEqual(try Data(contentsOf: paths.source), Data([1, 2, 3]))
    XCTAssertFalse(FileManager.default.fileExists(atPath: paths.source.path + ".partial"))
}
```

- [ ] **Step 2: Run `AnalysisSessionStoreTests` and verify missing methods**

- [ ] **Step 3: Implement provisional create and atomic install**

```swift
func createProvisional(_ session: AnalysisSession) throws -> AnalysisSessionPaths {
    let paths = try makePaths(
        id: session.id,
        ownerUserID: session.ownerUserID,
        sourceFileName: session.sourceFileName,
        createDirectories: true
    )
    guard !fileManager.fileExists(atPath: paths.manifest.path) else {
        throw CocoaError(.fileWriteFileExists)
    }
    do {
        try write(session, to: paths.manifest)
        return paths
    } catch {
        try? fileManager.removeItem(at: paths.directory)
        throw error
    }
}

func installSource(
    _ input: URL,
    for session: AnalysisSession,
    expectedOwnerUserID: String
) throws {
    guard session.ownerUserID == expectedOwnerUserID else {
        throw AnalysisSessionStoreError.ownerMismatch
    }
    let paths = try self.paths(id: session.id, ownerUserID: expectedOwnerUserID)
    let partial = URL(fileURLWithPath: paths.source.path + ".partial")
    try? fileManager.removeItem(at: partial)
    try fileManager.copyItem(at: input, to: partial)
    try applyStoragePolicy(to: partial)
    if fileManager.fileExists(atPath: paths.source.path) {
        _ = try fileManager.replaceItemAt(paths.source, withItemAt: partial)
    } else {
        try fileManager.moveItem(at: partial, to: paths.source)
    }
}
```

Retain `create(_:sourceURL:)` as a compatibility wrapper over the two methods.

- [ ] **Step 4: Run all store tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AnalysisSessionStoreTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Analysis/AnalysisSessionStore.swift MavioTests/AnalysisSessionStoreTests.swift
git commit -m "feat(ios): persist provisional photo sessions"
```

### Task 3: Add the Typed PhotoKit Service

**Files:**
- Create: `Mavio/Features/Analysis/PhotoLibraryVideoService.swift`
- Create: `MavioTests/PhotoLibraryVideoServiceTests.swift`

**Interfaces:**
- Produces: authorization, typed videos, stable sorting, thumbnails, local/cloud/unknown availability, changes, and source writes.
- Consumes: public PhotoKit APIs only; no `PHAsset` escapes into SwiftUI.

- [ ] **Step 1: Write failing pure tests**

```swift
func testSortUsesDateDescendingThenIdentifierAndMissingDatesLast() {
    let date = Date(timeIntervalSince1970: 100)
    let values = [
        PhotoLibraryVideo(id: "z", creationDate: nil, duration: 1),
        PhotoLibraryVideo(id: "b", creationDate: date, duration: 1),
        PhotoLibraryVideo(id: "a", creationDate: date, duration: 1),
        PhotoLibraryVideo(id: "c", creationDate: date.addingTimeInterval(1), duration: 1)
    ]
    XCTAssertEqual(PhotoLibraryVideo.sorted(values).map(\.id), ["c", "a", "b", "z"])
}

func testCloudMarkerOnlyShowsForPositiveNetworkRequirement() {
    XCTAssertTrue(PhotoLibraryAvailability.networkRequired.showsCloudMarker)
    XCTAssertFalse(PhotoLibraryAvailability.local.showsCloudMarker)
    XCTAssertFalse(PhotoLibraryAvailability.unknown.showsCloudMarker)
}

func testDurationFloorsToApprovedFormats() {
    XCTAssertEqual(AlbumDurationFormatter.string(seconds: 65.9), "1:05")
    XCTAssertEqual(AlbumDurationFormatter.string(seconds: 3_661.9), "1:01:01")
}
```

- [ ] **Step 2: Run `PhotoLibraryVideoServiceTests` and verify RED**

- [ ] **Step 3: Define the exact boundary**

```swift
enum PhotoLibraryAuthorization: Equatable, Sendable {
    case notDetermined, authorized, limited, denied

    init(_ status: PHAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .authorized: self = .authorized
        case .limited: self = .limited
        default: self = .denied
        }
    }
}

struct PhotoLibraryVideo: Identifiable, Equatable, Sendable {
    let id: String
    let creationDate: Date?
    let duration: TimeInterval

    static func sorted(_ values: [Self]) -> [Self] {
        values.sorted {
            switch ($0.creationDate, $1.creationDate) {
            case let (lhs?, rhs?) where lhs != rhs: return lhs > rhs
            case (nil, _?): return false
            case (_?, nil): return true
            default: return $0.id < $1.id
            }
        }
    }
}

enum PhotoLibraryAvailability: Equatable, Sendable {
    case local, networkRequired, unknown
    var showsCloudMarker: Bool { self == .networkRequired }
}

protocol PhotoLibraryVideoServing: Sendable {
    func authorization() async -> PhotoLibraryAuthorization
    func requestAuthorization() async -> PhotoLibraryAuthorization
    func videos() async throws -> [PhotoLibraryVideo]
    func thumbnailData(identifier: String, targetPixelSize: CGSize) async -> Data?
    func availability(identifier: String) async -> PhotoLibraryAvailability
    func changes() -> AsyncStream<Void>
    func writeAssetData(
        identifier: String,
        destinationURL: URL,
        networkAccessAllowed: Bool,
        progress: @escaping @Sendable (Double?) async -> Void
    ) async throws
}
```

Implement `PhotoLibraryVideoService` as an actor: request `.readWrite`; fetch only `.video`; return sorted values; use `PHCachingImageManager` for thumbnails; use a network-disabled public PhotoKit request for availability and show cloud only on a positive network-required result; observe library changes; stream asset bytes; cancel PhotoKit request IDs when the Swift task is cancelled.

- [ ] **Step 4: Add authorization/change tests with a fake and run**

Verify authorized/Limited are usable, denied/restricted map to denied, inserts/deletes re-sort, and selected-asset removal can be observed.

- [ ] **Step 5: Commit**

```bash
git add Mavio/Features/Analysis/PhotoLibraryVideoService.swift MavioTests/PhotoLibraryVideoServiceTests.swift
git commit -m "feat(ios): add photo library video service"
```

### Task 4: Model Single Selection, Permission Return, and One-Shot Submission

**Files:**
- Create: `Mavio/Features/Analysis/AlbumPickerModel.swift`
- Create: `MavioTests/AlbumPickerModelTests.swift`

**Interfaces:**
- Consumes: `PhotoLibraryVideoServing`.
- Produces: observable videos/caches/selection/permission and `submit(_:)` returning at most one Session ID.

- [ ] **Step 1: Write failing model tests**

```swift
func testSelectionTransfersAndRetapClears() {
    let model = AlbumPickerModel(service: FakePhotoLibraryVideoService.authorized)
    let first = PhotoLibraryVideo(id: "1", creationDate: nil, duration: 10)
    let second = PhotoLibraryVideo(id: "2", creationDate: nil, duration: 20)
    model.select(first)
    model.select(second)
    XCTAssertEqual(model.selectedID, "2")
    model.select(second)
    XCTAssertNil(model.selectedID)
}

func testRapidSubmitRunsExactlyOnce() async {
    let counter = SubmissionCounter()
    let model = AlbumPickerModel(service: FakePhotoLibraryVideoService.authorized)
    await model.replaceVideosForTesting([.init(id: "1", creationDate: nil, duration: 10)])
    model.select(model.videos[0])
    async let a = model.submit { video, data in await counter.submit(video.id, data) }
    async let b = model.submit { video, data in await counter.submit(video.id, data) }
    _ = await (a, b)
    XCTAssertEqual(await counter.count, 1)
}
```

- [ ] **Step 2: Run model tests and verify RED**

- [ ] **Step 3: Implement the observable surface**

```swift
@MainActor
@Observable
final class AlbumPickerModel {
    private(set) var videos: [PhotoLibraryVideo] = []
    private(set) var selectedID: String?
    private(set) var thumbnails: [String: Data] = [:]
    private(set) var availability: [String: PhotoLibraryAvailability] = [:]
    private(set) var showsPermissionAlert = false
    private(set) var isSubmitting = false
    private(set) var openedSettings = false
    let service: any PhotoLibraryVideoServing

    init(service: any PhotoLibraryVideoServing) { self.service = service }

    var selectedVideo: PhotoLibraryVideo? { videos.first { $0.id == selectedID } }
    func select(_ video: PhotoLibraryVideo) { selectedID = selectedID == video.id ? nil : video.id }

    func submit(
        _ action: @escaping @MainActor (PhotoLibraryVideo, Data?) async throws -> UUID
    ) async -> UUID? {
        guard !isSubmitting, let video = selectedVideo else { return nil }
        isSubmitting = true
        defer { isSubmitting = false }
        return try? await action(video, thumbnails[video.id])
    }
}
```

`load()` prompts only from not-determined; authorized/Limited load; denied sets the Alert. `handleSettingsReturn()` reloads or reports Home without showing the Alert again. The change stream re-sorts and clears selection if the selected ID disappears. Thumbnail failures remain black and selectable.

- [ ] **Step 4: Run model tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AlbumPickerModelTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Analysis/AlbumPickerModel.swift MavioTests/AlbumPickerModelTests.swift
git commit -m "feat(ios): model custom album selection"
```

### Task 5: Replace the System Picker With the Custom Album Page

**Files:**
- Modify: `Mavio/Features/Analysis/VideoPickerView.swift`
- Modify: `Mavio/Features/Analysis/HomeAnalysisFlow.swift`
- Modify: `Mavio/Design/MavioUI.swift`
- Add: `Mavio/Assets.xcassets/icon_album_selected.imageset/`
- Add: `Mavio/Assets.xcassets/icon_album_cloud.imageset/`
- Test: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: `AlbumPickerModel`, `createProvisionalSession(asset:thumbnailData:)`, `flow.showAnalysis`, `coordinator.enterSession`.
- Produces: approved Album geometry and direct Upload navigation.

- [ ] **Step 1: Add failing metric and asset tests**

```swift
func testAlbumMetrics() {
    XCTAssertEqual(VideoPickerView.Metrics.navigationHeight, 54)
    XCTAssertEqual(VideoPickerView.Metrics.columnCount, 3)
    XCTAssertEqual(VideoPickerView.Metrics.selectionSize, 24)
    XCTAssertEqual(VideoPickerView.Metrics.actionHorizontalMargin, 32)
    XCTAssertEqual(VideoPickerView.Metrics.actionHeight, 56)
    XCTAssertEqual(VideoPickerView.Metrics.actionBottomGap, 12)
    XCTAssertEqual(VideoPickerView.Metrics.actionCornerRadius, 30)
}
```

- [ ] **Step 2: Run `MavioUITests` and verify RED**

- [ ] **Step 3: Rewrite `VideoPickerView`**

Use these exact metrics:

```swift
static let navigationHeight: CGFloat = 54
static let backButtonSize: CGFloat = 44
static let backIconSize: CGFloat = 20
static let backVisualLeading: CGFloat = 24
static let columnCount = 3
static let selectionSize: CGFloat = 24
static let selectionInset: CGFloat = 6
static let cloudSize: CGFloat = 24
static let cloudInset: CGFloat = 4
static let durationHeight: CGFloat = 18
static let durationHorizontalPadding: CGFloat = 6
static let durationInset: CGFloat = 6
static let actionHorizontalMargin: CGFloat = 32
static let actionHeight: CGFloat = 56
static let actionBottomGap: CGFloat = 12
static let actionCornerRadius: CGFloat = 30
```

Build one `ScrollView` with `LazyVGrid` of three zero-spacing flexible columns. Cell side is `geometry.size.width / 3`; use Aspect Fill, black fallback, full-square Button hit target, selection at top/trailing 6, cloud at top/leading 4, and intrinsic duration capsule at trailing/bottom 6. The fixed action button sits in the outer ZStack, uses 32pt margins, 56pt height, 12pt safe-area gap, and opacity-only 0.20s easeInOut. Add bottom grid content space so the final row is 12pt above the button at maximum scroll.

The unselected marker is a transparent 24pt circle with 1pt white stroke; selected uses the approved untinted green-check asset with no scrim/shadow. The cloud marker is 24pt, appears only for `.networkRequired`, updates without animation, and never starts transfer. Duration uses Inter Regular11, fixed14 line height, white, height18, horizontal padding6, radius9, `rgba(18,18,24,0.90)`, and the floored formatter from Task 3. The button uses `#CBFF3D`, Inter Semi Bold15 `#1D1D1D`, radius30, and shadow `rgba(203,255,61,0.14)` offset(0,10) radius32.

Maintain scroll position when returning from Settings by preserving the same `VideoPickerView`/scroll identity. Normal Back destroys the route; a later Album entry constructs a new model and resets both scroll and selection.

Use the shared `MavioDialogView` with `Photos Access Required` / `Allow photo
library access in Settings to choose videos.`, emphasized `Open Settings`, and
secondary `Cancel`. Cancel returns Home; Open Settings records the transition
and opens the app Settings page. Use the approved shared dialog geometry and
motion rather than a UIKit system alert.

Submission creates the provisional Session, immediately calls `flow.showAnalysis(id)`, then `coordinator.enterSession(id)`. It does not await a local source.

- [ ] **Step 4: Delete the obsolete handoff UI**

Remove `.photosPicker`, `PhotosPickerItem`, `PhotoVideoImporter`, `importProgress`, its black scrim, progress bar, percentage, and Cancel. Remove importer files after:

```bash
! rg -n 'PhotoVideoImporter|ImportedVideo|PhotosPickerItem|importProgress|\.photosPicker\(' Mavio MavioTests
```

- [ ] **Step 5: Run UI tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Analysis/VideoPickerView.swift Mavio/Features/Analysis/HomeAnalysisFlow.swift \
  Mavio/Design/MavioUI.swift Mavio/Assets.xcassets MavioTests/MavioUITests.swift
git rm Mavio/Features/Analysis/PhotoVideoImporter.swift Mavio/Features/Analysis/ImportedVideo.swift
git commit -m "feat(ios): replace system picker with album grid"
```

### Task 6: Acquire, Copy, Validate, and Install the Source on Upload

**Files:**
- Create: `Mavio/Features/Analysis/VideoSourcePreparationService.swift`
- Create: `MavioTests/VideoSourcePreparationServiceTests.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`

**Interfaces:**
- Produces: `VideoSourcePreparationEvent`, `VideoSourcePreparationError`, `PreparedVideoSource`, and a validated local file.
- Consumes: PhotoKit asset identifier, owner-scoped temporary directory, PhotoKit service, and store installation API.

- [ ] **Step 1: Write failing progress and cleanup tests**

```swift
func testCopyUsesZeroThroughNineteenAndValidationEmitsTwenty() async throws {
    let recorder = PreparationRecorder()
    let service = VideoSourcePreparationService(
        source: FakePhotoSource(progress: [0, 0.5, 1]),
        validator: PassingVideoValidator()
    )
    _ = try await service.prepare(
        assetIdentifier: "asset",
        temporaryDirectory: temporaryRoot,
        progress: { await recorder.append($0) }
    )
    XCTAssertEqual(
        await recorder.values,
        [.downloading(nil), .preparing(0), .preparing(0.095),
         .preparing(0.19), .preparing(0.20)]
    )
}

func testValidationFailureDeletesTemporarySource() async {
    let service = VideoSourcePreparationService(
        source: FakePhotoSource(progress: [1]),
        validator: FailingVideoValidator()
    )
    await XCTAssertThrowsErrorAsync {
        _ = try await service.prepare(
            assetIdentifier: "asset",
            temporaryDirectory: self.temporaryRoot,
            progress: { _ in }
        )
    }
    XCTAssertEqual(try? FileManager.default.contentsOfDirectory(atPath: temporaryRoot.path), [])
}
```

- [ ] **Step 2: Run `VideoSourcePreparationServiceTests` and verify RED**

- [ ] **Step 3: Define and implement the preparation boundary**

```swift
enum VideoSourcePreparationEvent: Equatable, Sendable {
    case downloading(Double?)
    case preparing(Double)
}

enum VideoSourcePreparationError: Error, Equatable {
    case assetUnavailable, insufficientStorage, noVideoTrack, invalidDuration
}

struct PreparedVideoSource: Sendable {
    let temporaryURL: URL
    let duration: CMTime
    let byteCount: Int64
    let modificationDate: Date
}

protocol VideoValidating: Sendable {
    func validate(_ url: URL) async throws -> PreparedVideoSource
}

struct VideoSourcePreparationService: Sendable {
    let source: any PhotoLibraryVideoServing
    let validator: any VideoValidating

    func prepare(
        assetIdentifier: String,
        temporaryDirectory: URL,
        progress: @escaping @Sendable (VideoSourcePreparationEvent) async -> Void
    ) async throws -> PreparedVideoSource
}
```

Start with `.downloading(nil)` while PhotoKit has no fraction. Copy local bytes in chunks and emit `min(bytes / total * 0.19, 0.19)`; hold at 0.19 during AVFoundation video-track/duration validation; emit 0.20 only after success. Map capacity failure to `.insufficientStorage`, unavailable/revoked assets to `.assetUnavailable`, and delete all temporary files on failure/cancellation.

Map analyzer stages without interpolation: Detecting 20%-40%, Creating 40%-60%, Summary 60%-80%, and Finalizing 80%-100%. Filter any later analyzer `preparingVideo` callback so it cannot regress the committed preparation 20% boundary.

- [ ] **Step 4: Add provisional Session creation to the coordinator**

```swift
func createProvisionalSession(
    asset: PhotoLibraryVideo,
    thumbnailData: Data?
) async throws -> UUID

func enterSession(_ id: UUID)
func retrySession(_ id: UUID)
func leaveSession(_ id: UUID, destination: SessionLeaveDestination)
```

Create and insert the manifest before returning. Persist the current picker thumbnail as `session.png` asynchronously; black fallback is valid. After successful preparation, call `installSource`, update byte count/modification date/duration, set `.localFile`, clear `sourceAssetIdentifier`, persist, then start analyzer work. A missing/revoked asset keeps the Session and becomes `.failed/.preparingVideo/.preparing`.

- [ ] **Step 5: Run focused tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/VideoSourcePreparationServiceTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Analysis/VideoSourcePreparationService.swift \
  Mavio/Features/Analysis/AnalysisSessionCoordinator.swift MavioTests
git commit -m "feat(ios): prepare photo source on upload"
```

### Task 7: Add the Single-Slot LIFO Scheduler

**Files:**
- Create: `Mavio/Features/Analysis/AnalysisExecutionScheduler.swift`
- Create: `MavioTests/AnalysisExecutionSchedulerTests.swift`

**Interfaces:**
- Produces: leases/directives and enter/stop/terminal/release/logout methods.
- Consumes: coordinator lifecycle events; actor never owns navigation or persistence.

- [ ] **Step 1: Write failing deterministic state-machine tests**

```swift
private extension Array where Element == AnalysisSchedulerDirective {
    var startedLease: AnalysisExecutionLease? {
        compactMap { if case .start(let lease) = $0 { lease } else { nil } }.first
    }
    var startedSessionID: UUID? { startedLease?.sessionID }
    var cancelledSessionID: UUID? {
        compactMap { if case .cancel(let lease) = $0 { lease.sessionID } else { nil } }.first
    }
}
```

```swift
func testABCCompletionRestoresBThenA() async throws {
    let scheduler = AnalysisExecutionScheduler()
    let a = UUID(), b = UUID(), c = UUID()
    let startA = await scheduler.enter(a)
    let leaseA = try XCTUnwrap(startA.startedLease)
    XCTAssertEqual((await scheduler.enter(b)).cancelledSessionID, a)
    let startB = await scheduler.workerStopped(leaseA)
    let leaseB = try XCTUnwrap(startB.startedLease)
    XCTAssertEqual((await scheduler.enter(c)).cancelledSessionID, b)
    let startC = await scheduler.workerStopped(leaseB)
    let leaseC = try XCTUnwrap(startC.startedLease)
    let restoreB = await scheduler.completed(leaseC)
    XCTAssertEqual(restoreB.startedSessionID, b)
    XCTAssertEqual((await scheduler.completed(try XCTUnwrap(restoreB.startedLease))).startedSessionID, a)
}

func testSameActiveEntryIsIdempotent() async {
    let scheduler = AnalysisExecutionScheduler()
    let id = UUID()
    _ = await scheduler.enter(id)
    XCTAssertEqual(await scheduler.enter(id), [])
}

func testVisibleFailureHoldsUntilHomeRelease() async throws {
    let scheduler = AnalysisExecutionScheduler()
    let directive = await scheduler.enter(UUID())
    let lease = try XCTUnwrap(directive.startedLease)
    XCTAssertEqual(await scheduler.failed(lease, pageVisible: true), [])
    XCTAssertNil(await scheduler.activeLease)
    XCTAssertEqual(await scheduler.prioritySessionID, lease.sessionID)
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Implement exact scheduler surface**

```swift
struct AnalysisExecutionLease: Equatable, Sendable {
    let sessionID: UUID
    let token: UUID
}

enum AnalysisSchedulerDirective: Equatable, Sendable {
    case start(AnalysisExecutionLease)
    case cancel(AnalysisExecutionLease)
}

actor AnalysisExecutionScheduler {
    private var stack: [UUID] = []
    private var active: AnalysisExecutionLease?
    private var cancelling: AnalysisExecutionLease?
    private var failedHoldingPriority: UUID?

    var activeLease: AnalysisExecutionLease? { active }
    var prioritySessionID: UUID? { failedHoldingPriority ?? active?.sessionID ?? stack.last }
    func enter(_ sessionID: UUID) -> [AnalysisSchedulerDirective]
    func workerStopped(_ lease: AnalysisExecutionLease) -> [AnalysisSchedulerDirective]
    func completed(_ lease: AnalysisExecutionLease) -> [AnalysisSchedulerDirective]
    func failed(_ lease: AnalysisExecutionLease, pageVisible: Bool) -> [AnalysisSchedulerDirective]
    func releaseFailedPriority(_ sessionID: UUID) -> [AnalysisSchedulerDirective]
    func logout() -> [AnalysisSchedulerDirective]
    func isCurrent(_ lease: AnalysisExecutionLease) -> Bool { active == lease }
}
```

`enter` removes a prior duplicate, appends the ID, and cancels only a different active lease. It waits for `workerStopped` before issuing the replacement start. Completion removes the ID and starts stack.last. Visible failure retains the top priority without a worker; offscreen failure removes it and restores the previous ID. Ignore terminal callbacks with stale tokens. Logout clears all process-local scheduler state and returns at most one cancel directive.

- [ ] **Step 4: Add rapid-preemption and stale-token tests**

Cover repeated B entry, old A completion after cancellation, offscreen failure restoration, failed release, and logout.

- [ ] **Step 5: Run three deterministic passes and commit**

```bash
for i in 1 2 3; do
  xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
    -destination 'platform=iOS Simulator,name=iPhone 17' \
    -only-testing:MavioTests/AnalysisExecutionSchedulerTests CODE_SIGNING_ALLOWED=NO || exit 1
done
git add Mavio/Features/Analysis/AnalysisExecutionScheduler.swift MavioTests/AnalysisExecutionSchedulerTests.swift
git commit -m "feat(ios): schedule one priority analysis session"
```

### Task 8: Integrate Priority, Checkpoints, Retry, and Identity Guards

**Files:**
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Test: `MavioTests/AnalysisSessionCoordinatorTests.swift`

**Interfaces:**
- Consumes: scheduler directives, preparation events, analyzer progress/commit.
- Produces: one worker, durable pause/failure/completion, explicit enter/retry/leave/logout.

- [ ] **Step 1: Add coordinator tests**

Use a controlled async runner to prove one global invocation, A/B/C restore order, same-ID idempotence, active Home return retaining priority, visible failed hold, offscreen failed release, failed reentry waiting for Retry, completion release, logout rejection, and no reload auto-resume.

```swift
func testFailedSessionDoesNotExecuteUntilRetry() async throws {
    let fixture = try await makeFailedFixture()
    fixture.coordinator.enterSession(fixture.session.id)
    try await Task.sleep(for: .milliseconds(50))
    XCTAssertEqual(await fixture.runner.invocationCount, 0)
    fixture.coordinator.retrySession(fixture.session.id)
    try await waitUntil { await fixture.runner.invocationCount == 1 }
}
```

- [ ] **Step 2: Run coordinator tests and verify RED**

- [ ] **Step 3: Replace the task dictionary with one scheduler lease**

Keep:

```swift
private struct ActiveWorker {
    let lease: AnalysisExecutionLease
    let task: Task<Void, Never>
}
@ObservationIgnored private var activeWorker: ActiveWorker?
```

Apply directives by starting one worker or cancelling only the matching lease. Cancellation persists `.paused`, resets current-phase progress to `phase.baseFraction`, removes current-stage temporary output, then acknowledges `workerStopped`. Failure persists exact failure kind and reliable counts before notifying the scheduler. Completion persists first, releases the slot immediately, and emits navigation only when that Session page is visible.

Every callback uses:

```swift
guard await userCore.currentIdentity() == capturedIdentity,
      session(id: lease.sessionID)?.ownerUserID == capturedIdentity.userID,
      activeWorker?.lease == lease,
      await scheduler.isCurrent(lease) else { return }
```

The scheduler's `isCurrent` check returns true only for the active lease/token. Retry first wins, resets only current-stage partial state to the 0/20/40/60/80 base, preserves prior committed outputs, persists, then starts via the scheduler.

- [ ] **Step 4: Remove lifecycle auto-resume and background cancellation**

Delete the `scenePhase == .active` loop from `MainTabView`. Do not cancel simply on background. Keep explicit logout cancellation/checkpointing and ensure cold launch/login/reload only display persisted cards.

- [ ] **Step 5: Run coordinator/store tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
  -only-testing:MavioTests/AnalysisSessionStoreTests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Analysis/AnalysisSessionCoordinator.swift Mavio/App/MainTabView.swift MavioTests
git commit -m "feat(ios): integrate priority session execution"
```

### Task 9: Present Truthful Upload Progress, Failure, and Retry

**Files:**
- Create: `Mavio/Features/Analysis/AnalysisProgressPresentation.swift`
- Create: `MavioTests/AnalysisProgressPresentationTests.swift`
- Modify: `UploadAnalysisView.swift`, `AnalysisSessionCard.swift`, `AnalysisProgressRing.swift`, `AnalysisStageList.swift`
- Modify: `Mavio/Design/MavioUI.swift`
- Add: `Mavio/Assets.xcassets/icon_retry.imageset/`
- Add: `Mavio/Assets.xcassets/icon_analysis_warning.imageset/`
- Test: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: persisted Session state and coordinator Retry.
- Produces: exact status, stage rows, reliable statistics, endpoint-correct ring, and shared permission dialog.

- [ ] **Step 1: Write failing presentation tests**

```swift
func testStatusAndReliableCounts() {
    XCTAssertEqual(AnalysisProgressPresentation.status(state: .active, phase: .downloadingSource, failure: nil), "downloading")
    XCTAssertEqual(AnalysisProgressPresentation.status(state: .failed, phase: .preparingVideo, failure: .preparing), "preparing failed")
    XCTAssertEqual(AnalysisProgressPresentation.status(state: .failed, phase: .creatingClips, failure: .analysis), "analysis failed")
    XCTAssertEqual(AnalysisProgressPresentation.reliableCounts(phase: .creatingClips, hits: 9, clips: 4), .init(hits: 9, clips: 0))
    XCTAssertEqual(AnalysisProgressPresentation.reliableCounts(phase: .generatingSummary, hits: 9, clips: 4), .init(hits: 9, clips: 4))
}

func testRingFloorsAndKeepsCenterlineDotAtEndpoints() {
    XCTAssertEqual(AnalysisProgressPresentation.percent(0.999), 99)
    XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0))
    XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 1))
    XCTAssertEqual(AnalysisProgressRing.progressCenterlineRadius(for: 210), 99)
}
```

- [ ] **Step 2: Run tests and verify current endpoint/radius failures**

- [ ] **Step 3: Implement pure mapping and ring correction**

```swift
enum AnalysisProgressPresentation {
    struct Counts: Equatable { let hits: Int; let clips: Int }
    static func percent(_ fraction: Double) -> Int {
        Int((min(max(fraction, 0), 1) * 100).rounded(.down))
    }
    static func reliableCounts(phase: AnalysisPhase, hits: Int, clips: Int) -> Counts {
        switch phase {
        case .downloadingSource, .preparingVideo, .detectingBallHits: .init(hits: 0, clips: 0)
        case .creatingClips: .init(hits: hits, clips: 0)
        case .generatingSummary, .finalizingResults: .init(hits: hits, clips: clips)
        }
    }
}
```

Use `(diameter - lineWidth) / 2` for the white-dot orbit, no arc at 0, and dot visible at 0 and 100. Do not animate arc/numeric progress. Keep diameter210, stroke12, dot10, six-o'clock origin, clockwise direction, round cap, and approved gradient.

- [ ] **Step 4: Implement status visuals and stage states**

Use supplied scale sets as `icon_retry` (16pt visual, 22pt hit, 0.5 opacity) and `icon_analysis_warning` (18pt, display-only). Active download/preparation/analysis uses the current 16pt one-second spinner; completion uses current gray18 check. Rows are completed/loading/failed/inactive; loading preserves the existing 18pt/2pt/1.4s cycle.

The status mapper must cover every exact value: active download `downloading`; active preparation/analysis `analyzing`; failures `download failed`, `preparing failed`, or `analysis failed`; completion `complete`. During iCloud acquisition, Preparing is the loading row, later rows are muted, large ring is empty at 0 with only the six-o'clock white dot, center reads `0%` and `ANALYZING`, and both statistics are 0. On failure, retain reliable ring/count state; the failed row stays active and shows only the warning asset.

- [ ] **Step 5: Remove old failure Alert**

Processing errors remain in Upload state. Only permission retry uses the shared
`MavioDialogView` with `Photos Access Required` / `Allow photo library access in
Settings to choose videos.`, emphasized `Open Settings`, and secondary `Cancel`.
Cancel leaves the user on Upload; Open Settings delegates to the coordinator.

Settings return does not retry. Only the 22pt Retry target calls `retrySession`.

- [ ] **Step 6: Run tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AnalysisProgressPresentationTests \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
git add Mavio/Features/Analysis Mavio/Design/MavioUI.swift Mavio/Assets.xcassets MavioTests
git commit -m "feat(ios): present upload progress and retry"
```

### Task 10: Align Home Status, Entry, Completion, and Manual Recovery

**Files:**
- Modify: `Mavio/App/HomeView.swift`, `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Analysis/HomeAnalysisFlow.swift`, `AnalysisSessionCoordinator.swift`
- Test: `MavioTests/AnalysisSessionCoordinatorTests.swift`, `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: new state/phase/failure and completion signal.
- Produces: exact Home metadata, manual resume, zero/nonzero routing, and no navigation theft.

- [ ] **Step 1: Add failing status/routing tests**

```swift
func testHomeStatusCopy() {
    XCTAssertEqual(HomeSessionStatus.copy(state: .active, phase: .downloadingSource, failure: nil), "downloading")
    XCTAssertEqual(HomeSessionStatus.copy(state: .paused, phase: .downloadingSource, failure: nil), "download paused")
    XCTAssertEqual(HomeSessionStatus.copy(state: .paused, phase: .creatingClips, failure: nil), "analysis paused")
    XCTAssertEqual(HomeSessionStatus.copy(state: .failed, phase: .downloadingSource, failure: .download), "download failed")
}
```

- [ ] **Step 2: Run and verify RED**

- [ ] **Step 3: Implement exact Home copy and routes**

Active/failure/paused rows render `<duration> | <approved status>`; no Home warning color/spinner. Completed rows retain `<duration> | N shots | N clips`. Completed nonempty opens Clips, completed zero opens Upload, and every unfinished/failed Session opens Upload. Upload appearance establishes priority; a failed Session does not execute until Retry.

The complete Home status table is: active iCloud `downloading`; active local work `analyzing`; failed iCloud `download failed`; failed preparation `preparing failed`; failed analyzer `analysis failed`; interrupted iCloud `download paused`; interrupted local work `analysis paused`.

- [ ] **Step 4: Keep the 600ms hold without background navigation**

Set `completedSessionID` only for a nonempty completion whose Upload page is visible. Background completion/failure updates persistence/Home and scheduler only. Zero clips never emits the Clips signal.

- [ ] **Step 5: Run tests and commit**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
git add Mavio/App Mavio/Features/Analysis MavioTests
git commit -m "feat(ios): route resumable analysis sessions"
```

### Task 11: Integration and Device Verification

**Files:**
- Modify only files required by failures; do not broaden scope.

**Interfaces:**
- Consumes: Tasks 1-10.
- Produces: verified Album-to-Upload-to-Clips behavior.

- [ ] **Step 1: Audit removed paths and semantic assets**

```bash
! rg -n 'importProgress|\.photosPicker\(|PhotosPickerItem|PhotoVideoImporter|ImportedVideo' Mavio
rg -n 'iconAlbumSelected|iconAlbumCloud|iconRetry|iconAnalysisWarning' Mavio/Design/MavioUI.swift
find Mavio/Assets.xcassets/icon_album_selected.imageset \
     Mavio/Assets.xcassets/icon_album_cloud.imageset \
     Mavio/Assets.xcassets/icon_retry.imageset \
     Mavio/Assets.xcassets/icon_analysis_warning.imageset -maxdepth 1 -type f -print
```

Expected: obsolete-path search has no matches; each image set has `Contents.json` plus complete scale files.

- [ ] **Step 2: Run analysis/app tests**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:MavioTests/PhotoLibraryVideoServiceTests \
  -only-testing:MavioTests/AlbumPickerModelTests \
  -only-testing:MavioTests/VideoSourcePreparationServiceTests \
  -only-testing:MavioTests/AnalysisExecutionSchedulerTests \
  -only-testing:MavioTests/AnalysisProgressPresentationTests \
  -only-testing:MavioTests/AnalysisSessionStoreTests \
  -only-testing:MavioTests/AnalysisSessionCoordinatorTests \
  -only-testing:MavioTests/MavioUITests CODE_SIGNING_ALLOWED=NO
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 3: Run package and simulator builds**

```bash
swift test --package-path Packages/MavioTennisAnalysis
xcodebuild -project Mavio.xcodeproj -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

Expected: package tests pass and app build reports `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Run signed-device matrix**

On the configured iPhone verify full/Limited/denied permissions, Settings return, iCloud marker and interruption/retry, direct Album-to-Upload navigation, background continuation when allowed, force-quit/manual recovery, A/B/C restore order, zero-clip success, and nonempty Clips routing. Record exact build command/device ID and observations in the implementation report.

- [ ] **Step 5: Check scope and commit integration fixes**

```bash
git diff --check
git status --short
git diff --stat
git add Mavio MavioTests
git commit -m "test(ios): verify album and analysis recovery"
```
