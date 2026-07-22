# iOS Camera Recording Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Each implementation task starts test-first, receives an independent code review, and is not considered complete until its focused verification passes.

**Goal:** Add the complete iOS landscape recording flow from Home/Profile guidance through Camera capture, immediate Upload navigation, recoverable file preparation, account-owned Session persistence, and integration with the existing single analysis scheduler.

**Architecture:** Keep `MainTabView` as the composition root, `AnalysisSessionCoordinator` as the Session owner, and `AnalysisExecutionScheduler` as the only analysis executor. Add one recording feature boundary with injectable storage/permission/capability/capture/writer adapters. Guidance does not reserve analysis capacity; entering Camera preview does. A recording Draft is created only when the user starts recording. Stopping immediately navigates to the existing Upload screen while writer finalization, A/V validation, atomic move, Session formalization, and thumbnail generation run as the Upload `Preparing video` operation.

**Tech Stack:** Swift 6, SwiftUI, Observation, AVFoundation, AudioToolbox, VideoToolbox/AVAssetWriter, XCTest, `xcodebuild`, iOS 17, iPhone-only.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens` on branch `codex/ui-design-tokens`.
- `.superpowers/sdd/queued-ios-recording-video.md` is the binding product specification. Confirmed point values there override Lanhu half-size/@2x annotations.
- Preserve all existing dirty and untracked work. Inspect every touched file first, never revert unrelated edits, and stage only Camera-specific files or exact Camera hunks.
- Use the existing `AnalysisSessionCoordinator`, `AnalysisExecutionScheduler`, Upload UI, file-preparation Retry presentation, progress ring/stage list, thumbnail generator, account identity fence, and Home Session cards. Do not create a second scheduler, duplicate Upload retry UI, or reintroduce the custom album `importProgress` HUD.
- Home `Record now` performs checks in this exact order: storage, Camera permission, Microphone permission even if Camera is denied, static capability, guide state. Capability checks must not activate privacy indicators.
- Camera work starts after those checks and, when required, after the guide. Merely viewing guidance never pauses analysis. The analysis reservation begins when the Camera preview route starts and initializes in parallel with capture readiness.
- Draft creation starts on record tap before the first sample, not when guidance or Camera preview appears.
- User stop never waits for `finishWriting`: capture closes at a host-time boundary, Camera exits in `0.2s`, and Upload owns all remaining preparation.
- Photo imports retain copy semantics. Recorded output uses a distinct same-volume move/rename API and `NSFileProtectionCompleteUnlessOpen`.
- Fixed typography; do not opt these screens into Dynamic Type. VoiceOver copy is deferred by product decision.
- Do not add dependencies, H.264 fallback, media segmentation, Photos auto-save, location/device/user metadata, live duration, fps labels, zoom HUD, tap-to-focus, or volume-button recording.
- Automated tests and simulator verification are required. Physical-device Camera, codec, thermal, microphone, orientation, permission, and pixel audits are explicitly deferred by the user for this batch; record them as unverified rather than claiming success.

## Bound Design Assets

Re-fetch the five Lanhu pages by exact image ID and install complete iOS `1x/2x/3x` sets under semantic names. Verify every raster visually before final naming and record pixel dimensions plus SHA-256 in the task notes.

- Tripod #25, image `58c4bc4d-2d5c-4d58-a404-438a973e14d4`: complete `300x200pt` art, close `18pt`, next `32pt`.
- Height #77, image `e5b648c2-078f-462f-b566-f7d6d74d2893`: close, next, back, and four `142x110pt` frames ordered GOOD / BETTER / OPTIMAL / SUBOPTIMAL after visual inspection.
- Zoom #22, image `f1dfd12a-e33e-407b-bdeb-1298f375e1c1`: close, next, back, and four `142x110pt` frames ordered GOOD / BETTER / OPTIMAL / SUBOPTIMAL.
- Reminders #23, image `b1e91a3d-6099-43e1-842a-7090547b6fe5`: close, back, three complete `40x40pt` colored-circle reminder icons, and final `40x40pt` Camera icon.
- Camera #26, image `991b314c-15c1-4103-9b48-7e875767d970`: exact close `18pt`. Alignment and record controls are code-native shapes from the approved point/color values.

---

### Task 1: Project Configuration, Asset Catalog, and Recording Tokens

**Files:**
- Modify: `Mavio.xcodeproj/project.pbxproj`
- Modify: `Mavio/Info-Debug.plist`
- Modify: `Mavio/Design/MavioUI.swift`
- Create: `Mavio/Assets.xcassets/recording_*.imageset/Contents.json` plus exact Lanhu PNGs
- Create: `MavioTests/RecordingProjectConfigurationTests.swift`

**Interfaces:**
- `MavioUI.Assets.recordingGuideClose`, `recordingGuideNext`, `recordingGuideBack`
- `MavioUI.Assets.recordingTripod`, four Height assets, four Zoom assets
- Three Reminder assets and `recordingGuideCamera`
- `RecordingDesign` color, typography, size, spacing, and motion constants

- [x] **Step 1: Add failing configuration tests**

Assert that the app bundle exposes the exact Camera and Microphone purpose strings, every semantic image name loads, all image scales are available, and the reusable design constants equal the binding specification. Add a source audit that Release has generated-plist `INFOPLIST_KEY_NSCameraUsageDescription` and `INFOPLIST_KEY_NSMicrophoneUsageDescription` values.

- [x] **Step 2: Run focused tests and verify RED**

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/MavioCameraTask1 test \
  -only-testing:MavioTests/RecordingProjectConfigurationTests \
  CODE_SIGNING_ALLOWED=NO
```

Expected: missing assets/constants/purpose strings fail.

- [x] **Step 3: Install exact Lanhu assets**

Use `lanhu_get_design_slices` with the exact image IDs above and the page index as `design_name` where duplicate names exist. Download all iOS scales locally, inspect the four-frame semantic ordering, deduplicate only byte-identical rasters, and never reference remote URLs at runtime.

- [x] **Step 4: Add purpose strings and tokens without overwriting dirty work**

Add Debug plist entries and Release generated-plist build settings. Merge the asset names and recording tokens into the current `MavioUI.swift`; preserve existing user changes.

- [x] **Step 5: Verify GREEN and build both configurations**

Run the focused test, Debug simulator build, and Release `build-for-testing` with signing disabled. Commit only Task 1 files/hunks.

### Task 2: Guide State and Ordered Record Entry Gate

**Files:**
- Create: `Mavio/Features/Recording/RecordingGuideStore.swift`
- Create: `Mavio/Features/Recording/RecordingEntryGate.swift`
- Create: `Mavio/Features/Recording/RecordingSystemAdapters.swift`
- Create: `MavioTests/RecordingGuideStoreTests.swift`
- Create: `MavioTests/RecordingEntryGateTests.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`

**Interfaces:**
- `RecordingGuideStore.hasSeenGuide(userID:)`, `markSeen(userID:)`, `clear(userID:)`
- `RecordingEntryGate.begin()` returning one terminal decision
- Injectable `RecordingCapacityReading`, `RecordingPermissionAuthorizing`, `RecordingCapabilityChecking`, `RecordingSettingsOpening`
- Entry outcomes for guide, Camera, low storage, permission alert, Camera unavailable, and microphone unavailable

- [x] **Step 1: Test guide persistence RED**

Cover per-user/per-install isolation, logout persistence, explicit account-deletion clearing, no marking on Close, marking on Skip/complete from either source, and process-only current-page retention without persisting the page index.

- [x] **Step 2: Test entry ordering and reentrancy RED**

Assert exactly one active attempt, unchanged button visual state, `<= 512MiB` blocks before permissions, capacity-read failure continues, Camera then Microphone are requested in order, Microphone is requested after Camera denial, and capability/guide state run only after permission resolution.

- [x] **Step 3: Test Settings return semantics RED**

Cover combined and single denial copy, Cancel termination, Open Settings, no repeated alert in the same attempt after returning still denied, and capability + guide recheck after returning allowed.

- [x] **Step 4: Implement adapters and state machine**

Use `URLResourceKey.volumeAvailableCapacityForImportantUsageKey`, `AVCaptureDevice.authorizationStatus/requestAccess`, `UIApplication.openSettingsURLString`, and an injected static capability service. Do not instantiate or start an `AVCaptureSession` in this gate.

- [x] **Step 5: Integrate account deletion seam**

Preserve `UserCore` dirty changes. Add explicit guide-state deletion next to account-data deletion; logout must not clear it.

- [x] **Step 6: Verify focused tests GREEN**

Run both new test classes and commit exact Task 2 hunks.

### Task 3: Static Capability Probe and Recording Configuration Selection

**Files:**
- Create: `Mavio/Features/Recording/RecordingConfiguration.swift`
- Create: `Mavio/Features/Recording/RecordingCapabilityService.swift`
- Create: `MavioTests/RecordingCapabilityServiceTests.swift`

**Interfaces:**
- `RecordingVideoMode`: `hevc1080p60CBR`, `hevc1080p60VBR`, `hevc1080p30CBR`, `hevc1080p30VBR`
- `RecordingConfigurationSelector.select(from:)`
- `AVRecordingCapabilityProbe` reporting rear-wide format, HEVC encoder/profile/rate-control support, built-in mic, AAC-LC support

- [x] **Step 1: Add selector tests RED**

Cover exact fallback order, 16/24Mbps 60fps rates, 10/15Mbps 30fps rates, no H.264 fallback, Camera failure when every video option fails, and Microphone failure when built-in mic or AAC is unavailable.

- [x] **Step 2: Add media-setting tests RED**

Assert 1920x1080, fixed `1/60` or `1/30`, HEVC Main/Auto Level, realtime, B-frames, 1-second maximum keyframe interval, Rec.709 SDR 8-bit NV12 video-range, AAC-LC 48kHz mono 128kbps, video timescale 600, audio timescale 48000, and 5-second MOV fragment interval.

- [x] **Step 3: Implement pure selection and static AVFoundation probe**

Enumerate devices/formats and query encoder/audio capabilities without starting capture or configuring an active audio session. Keep CBR and constrained VBR support explicit and injectable for tests.

- [x] **Step 4: Verify privacy-safe behavior and GREEN**

Unit-test the pure selector. Add a code audit that capability probing contains no `startRunning`, `setActive(true)`, or permission request. Commit Task 3.

### Task 4: Recording Flow, Orientation, and App Routing

**Files:**
- Create: `Mavio/Features/Recording/RecordingFlow.swift`
- Create: `Mavio/Features/Recording/RecordingOrientationController.swift`
- Create: `Mavio/Features/Recording/RecordingFlowView.swift`
- Modify: `Mavio/App/MavioApp.swift`
- Modify: `Mavio/Features/Analysis/HomeAnalysisFlow.swift`
- Modify: `Mavio/App/HomeView.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Create: `MavioTests/RecordingFlowTests.swift`

**Interfaces:**
- `RecordingSource.home`, `.profile`
- Route states for checking, guide page, Camera initialization/preview/recording/exiting
- `RecordingOrientationController.enterLandscape()`, `leaveForPortrait()`
- `RecordingFlow.start(source:)`, `closeGuide()`, `skipGuide()`, `advanceGuide()`, `backGuide()`

- [x] **Step 1: Add flow transition tests RED**

Cover Home checked entry to guide/Camera, Profile always entering page 1, exact guide order, Home Skip/final entering Camera, Profile Skip/final returning Profile, Close not marking seen, no edge-back/swipe route, and transition input lock for `0.25s`.

- [x] **Step 2: Add orientation/lifecycle tests RED**

Assert recent valid landscape orientation wins, default landscapeRight, 180-degree rotation cannot change the locked orientation, portrait is restored on exit, guide/Camera disable idle timer, and brightness is never changed.

- [x] **Step 3: Implement full-screen routing**

Use one full-screen recording presentation above tabs. Keep the shared in-app permission dialog portrait. Rotate before guide/Camera, show `#0C0C10`, then fade `0.2s`. Wire Home `Record now` and Profile `Recording tips`; leave existing upload and Clips routes intact.

- [x] **Step 4: Preserve dirty composition-root edits**

Patch `MainTabView`, `HomeView`, and `HomeAnalysisFlow` narrowly. Do not replace current coordinator/flow ownership or unrelated Profile/Clips changes.

- [x] **Step 5: Verify focused tests and simulator route smoke**

Use injected gates/capabilities so simulator can reach guide and Camera placeholder states without real hardware. Commit Task 4.

### Task 5: Exact Landscape Guidance UI

**Files:**
- Create: `Mavio/Features/Recording/RecordingGuideView.swift`
- Create: `Mavio/Features/Recording/RecordingGuidePages.swift`
- Create: `Mavio/Features/Recording/RecordingGuideLayout.swift`
- Create: `MavioTests/RecordingGuideLayoutTests.swift`
- Modify: `MavioTests/MavioUITests.swift` only through exact Camera-specific hunks

**Interfaces:**
- Pure layout functions for regular and compact landscape widths
- Tripod, Height, Zoom, and Reminders page views
- Press-state controls with the bound hit targets and durations

- [x] **Step 1: Add geometry/copy tests RED**

Assert all approved fixed sizes, insets, lines, colors, fonts, hit targets, and copy. Verify Tripod `300x200`, Height/Zoom `142x110` with `7pt` gaps, Reminders `360x218`, navigation circles `56`, final Camera circle `80`, and page transition `0.25s`.

- [x] **Step 2: Add compact-width equation tests RED**

For iPhone SE landscape, keep each outside image edge `23pt` from the adjacent `56pt` navigation visual edge and preserve `7pt` gaps. Only images scale down proportionally, align to physical pixels, and never exceed `142x110`; labels stay fixed and centered to the image axes.

- [x] **Step 3: Implement exact views**

Use Lanhu rasters, no drawn substitutes. Disable scrolling, swiping, page dots, and system edge pop. Keep status bar/Home Indicator white and all transition controls disabled during motion.

- [x] **Step 4: Add deterministic screenshot fixtures**

Expose test launch arguments for all four pages, both landscape directions, regular width, and compact width. Record simulator screenshots for structural review; do not call this a physical pixel audit.

- [x] **Step 5: Verify tests/build and independent visual review**

Commit Task 5 after layout tests and screenshot inspection pass.

### Task 6: Camera Reservation in the Existing Analysis Scheduler

**Files:**
- Modify: `Mavio/Features/Analysis/AnalysisExecutionScheduler.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `MavioTests/AnalysisExecutionSchedulerTests.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`

**Interfaces:**
- `beginCameraReservation()`
- `cancelCameraReservation()`
- `promoteCameraReservation(to sessionID: UUID)`
- Idempotent reservation token/generation so stale callbacks cannot resume or promote work

- [x] **Step 1: Add scheduler tests RED**

Assert guidance has no scheduler effect; Camera preview reservation checkpoints/stops the active worker; cancellation resumes the prior Session; promotion makes the valid recorded Session priority; and completion/failure follows existing priority resumption rules.

- [x] **Step 2: Add race tests RED**

Cover duplicate begin/cancel, stale reservation tokens, logout/account switch, reservation while no worker exists, valid promotion after prior worker stops, and no second concurrent worker.

- [x] **Step 3: Extend the single scheduler**

Add an explicit reservation state rather than abusing failed-priority state or creating a Draft early. Expose coordinator methods that capture the current `UserCore.Identity` generation.

- [x] **Step 4: Verify existing and new scheduler tests GREEN**

Run complete scheduler/coordinator tests and commit only Task 6 hunks.

### Task 7: Account-Owned Recording Draft and Atomic Finalization Storage

**Files:**
- Modify: `Mavio/Domain/AnalysisSession.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionStore.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Create: `Mavio/Features/Recording/RecordingDraft.swift`
- Modify: `MavioTests/AnalysisSessionStoreTests.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`
- Create: `MavioTests/RecordingDraftTests.swift`

**Interfaces:**
- `createRecordingDraft(startedAt:identity:)`
- Draft output `recording_<UUID>.mov` within the account Session directory and same volume
- `finalizeRecordedSourceByMoving(_:for:expectedOwnerUserID:)`
- `AnalysisSession.correctedSourceMetadata(byteCount:modificationDate:duration:)`
- Hidden/recoverable Draft manifest state

- [x] **Step 1: Add Draft ownership/recovery tests RED**

Assert Draft is created before samples, tied to the current user/generation, hidden from other accounts, uses Application Support, is excluded from backup, and applies `NSFileProtectionCompleteUnlessOpen` to recording files.

- [x] **Step 2: Add atomic move tests RED**

Verify same-volume rename to `source.mov`, no copy fallback, rejection of external/cross-session input, preservation of Photo import copy behavior, recoverable hidden Draft after valid MOV/formalization failure, and cleanup of invalid orphan partial/temp files.

- [x] **Step 3: Add metadata correction tests RED**

Cover provisional title/time/duration from start tap and common-sample host interval, final byte count/modification date/common-track duration correction, and manifest round-trip compatibility with existing Sessions.

- [x] **Step 4: Implement conservative model/store evolution**

Add replacement-copy helpers instead of broad mutability. Keep existing decoded manifests compatible. Scope the new protection/move rules to recording outputs unless tests demonstrate an intentional common policy.

- [x] **Step 5: Verify full store/coordinator suites GREEN**

Commit Task 7 exact hunks.

### Task 8: Timestamp, Terminal-Event, and Writer Core

**Files:**
- Create: `Mavio/Features/Recording/RecordingTimeline.swift`
- Create: `Mavio/Features/Recording/RecordingWriter.swift`
- Create: `Mavio/Features/Recording/RecordingTerminalEvent.swift`
- Create: `MavioTests/RecordingTimelineTests.swift`
- Create: `MavioTests/RecordingWriterTests.swift`

**Interfaces:**
- Pure A/V common-start timeline normalizer
- Host-time stop boundary and common-end trimming policy
- First-terminal-event arbiter
- Injectable writer inputs/adaptor around `AVAssetWriter`
- Recoverable finalization handle transferred to Upload without awaiting completion

- [x] **Step 1: Test common-start behavior RED**

Cover audio-first/video-first arrival, unilateral sample discard, both tracks starting within 3 seconds, 3-second timeout, normalization to zero using `CMTime`, and exact created-at/provisional-duration semantics.

- [x] **Step 2: Test stop and buffering behavior RED**

Assert samples after the host boundary are rejected, B-frames at or before the boundary flush, tracks trim to a common endpoint, video may drop under backpressure, audio buffers no more than 500ms, and audio overflow/write failure becomes terminal. A Close/discard terminal event remains provisional until durable draft deletion succeeds. If that deletion fails, clear only the matching Close/discard event, restore the previous Camera state and storage polling, and permit a later terminal event to win.

- [x] **Step 3: Test first-event-wins RED**

Race user stop, Close/discard, background, low storage, thermal, runtime reset, mic loss, writer failure, and startup failure. Assert only the first terminal outcome controls persistence, haptics, navigation, and toast intent, except that a matching Close/discard reservation is rolled back when durable deletion fails. After rollback, preserve common-start state and allow the next valid terminal event to become authoritative.

- [x] **Step 4: Implement writer settings and lifecycle**

Use source timestamps, realtime inputs, Identity track transform, 5-second MOV fragments, one unbounded MOV, first-frame IDR, maximum 1-second keyframe interval, and no metadata. Make `requestStop(boundary:)` return immediately with a finalization handle.

- [x] **Step 5: Verify focused deterministic tests GREEN**

Use fake inputs/sample timestamps; do not require simulator Camera hardware. Commit Task 8.

### Task 9: AV Capture Graph, Readiness, Zoom, and Runtime Recovery

**Files:**
- Create: `Mavio/Features/Recording/CameraCaptureService.swift`
- Create: `Mavio/Features/Recording/CameraCaptureGraph.swift`
- Create: `Mavio/Features/Recording/CameraPreviewView.swift`
- Create: `MavioTests/CameraCaptureServiceTests.swift`

**Interfaces:**
- Injectable capture graph protocol and AVFoundation implementation
- Readiness barrier: first preview frame + built-in mic warmup + encoder ready
- `prepare(configuration:orientation:)`, `startRecording(draft:)`, `stop(boundary:)`, `discard()`, `rebuildOnce()`
- `setZoom(_:)` clamped to `1...3`

- [x] **Step 1: Test readiness and timeout RED**

Assert controls remain hidden until all three readiness signals, Close remains usable, 5-second timeout returns Camera Unavailable, startup cancellation cleans the Draft/output, and second record tap is ignored until both tracks truly start.

- [x] **Step 2: Test device configuration RED**

Cover rear main wide only, fixed fps/exposure duration, stabilization off, SDR/Rec.709/NV12, distortion correction when supported, low-light boost off, continuous AF/AE/AWB at center, 0EV, subject monitoring, far/smooth focus when supported, face AF/AE off, and physically upright landscape output.

- [x] **Step 3: Test audio session and route behavior RED**

Assert `.record + .measurement`, no mix/Bluetooth/HFP, rear built-in mic preference with default built-in fallback, no voice processing, route-loss terminal event, and `notifyOthersOnDeactivation` cleanup.

- [x] **Step 4: Test runtime behavior RED**

Cover one media-services reset rebuild preserving zoom, second/failing rebuild exit, preview interruption recovery without toast, serious pressure continuation, critical/shutdown terminal result, and Camera reservation cancellation on init failure.

- [x] **Step 5: Test zoom RED and implement service**

Pinch is available only in idle preview, clamps `startZoom * scale` to `1...3`, retains on release, resets on new entry, preserves on rebuild, and locks during recording. Implement capture queues with no privacy activation during the earlier capability gate.

- [x] **Step 6: Verify focused tests and simulator compile GREEN**

Commit Task 9. Hardware behavior remains in the deferred device matrix.

### Task 10: Camera UI and Lifecycle State Machine

**Files:**
- Create: `Mavio/Features/Recording/CameraViewModel.swift`
- Create: `Mavio/Features/Recording/CameraView.swift`
- Create: `Mavio/Features/Recording/CameraLayout.swift`
- Modify: `Mavio/Features/Recording/RecordingFlowView.swift`
- Create: `MavioTests/CameraViewModelTests.swift`
- Create: `MavioTests/CameraLayoutTests.swift`

**Interfaces:**
- Explicit states: initializing, preview, starting, recording, exiting, terminal
- UI actions: Close, record/stop, pinch, scene interruption, thermal/storage/runtime events
- Navigation output distinguishes Home failure/discard from Upload with optional post-transition toast

- [x] **Step 1: Add state-machine tests RED**

Cover immediate Camera reservation on preview entry, parallel capture initialization, Close during init/preview/start/recording, background before true start, user/automatic stop, start failure, invalid runtime partial, and valid runtime partial.

- [x] **Step 2: Add automatic-stop tests RED**

Check storage every 1 second during recording with `<=512MiB` stopping, capacity-read retry on failure, thermal/runtime/mic outcomes, no haptic for automatic stops, light haptic for user start/stop, and toast only after Upload transition.

- [x] **Step 3: Add exact layout tests RED**

Assert full-screen Aspect Fill; 80% entry mask; centered `430x16` alignment box; caption offset/copy; Close `44` at safe top `56`/left `24`; record outer `68`, inner idle `40`, active `24`/radius `4`, right safe `24`; all colors, strokes, and `0.2s` transitions.

- [x] **Step 4: Implement exact SwiftUI UI**

Initialization shows only close and centered existing spinner at `32x32`. Ready crossfades to preview/controls. Starting recording fades guidance mask/copy without movement. Record shape changes immediately; user stop shows spinner only for the `0.2s` exit.

- [x] **Step 5: Implement lifecycle cleanup**

Release capture, microphone, audio session, idle timer, and reservation according to the terminal result. Close while recording discards without confirmation/toast. Camera never waits on writer finalization.

- [x] **Step 6: Verify focused suites and simulator screenshots**

Use fake capture for deterministic landscape Camera states. Commit Task 10.

### Task 11: Upload Preparing Finalization and Manual Retry

**Files:**
- Create: `Mavio/Features/Recording/RecordedSourcePreparationService.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `Mavio/Features/Analysis/VideoSourcePreparationService.swift` only if a shared protocol is required
- Modify: `Mavio/Features/Analysis/UploadAnalysisView.swift`
- Modify: `Mavio/Features/Analysis/AnalysisProgressPresentation.swift`
- Create: `MavioTests/RecordedSourcePreparationServiceTests.swift`
- Modify: `MavioTests/AnalysisSessionCoordinatorTests.swift`

**Interfaces:**
- Recorded preparation payload containing Draft, writer finalization handle, stop reason, and provisional common duration
- Existing preparation state/events extended to local recorded output
- Retry uses the same failed-preparing state and `22x22` target as iCloud/file preparation

- [x] **Step 1: Add immediate-navigation tests RED**

Assert stop captures boundary, disables Camera controls, releases capture/audio immediately, requests Upload navigation before writer completion, and Upload presents ring `0%` with only track + six-o'clock white point, `0% / ANALYZING`, and `Preparing video` loading.

- [x] **Step 2: Add finalization/validation tests RED**

Cover writer flush, readable video and audio tracks, positive common duration, common-end trim, atomic move, manifest correction, async thumbnail at 1 second or 0 for duration `<=1s`, and no strict codec revalidation after the writer used an accepted configuration.

- [x] **Step 3: Add error and Retry tests RED**

Recoverable writer/background/formalization preparation failure remains on Upload with no toast and manual Retry; Retry icon becomes existing spinner and prevents duplicate taps. Repeated failure restores Retry. Corruption/missing track/zero common duration deletes Session, returns Home with Recording Failed, and releases/resumes prior analysis.

- [x] **Step 4: Implement recorded preparation through the existing Upload contract**

Generalize only the source-preparation boundary needed to accept recorded output. Do not duplicate `UploadAnalysisView` alert/retry code and do not make a recorded Session look like `.photoAsset`.

- [x] **Step 5: Preserve Back/background semantics**

Back during preparation immediately returns Home without discard or confirmation. Continue when the process permits; start analysis only in foreground. After kill/suspend or failed background task, opening the Session does not auto-resume; manual Retry is required.

- [x] **Step 6: Verify focused and complete analysis tests GREEN**

Commit Task 11 exact hunks.

### Task 12: End-to-End Scheduler, Recovery, and Account Integration

**Files:**
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `Mavio/Features/Recording/RecordingFlow.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionCoordinator.swift`
- Modify: `Mavio/Features/Analysis/AnalysisSessionStore.swift`
- Create: `MavioTests/RecordingIntegrationTests.swift`
- Modify: `MavioTests/MavioUITests.swift` only through exact Camera-specific hunks

**Interfaces:**
- One end-to-end flow from checked entry through guide/Camera/Draft/Upload
- Cold-start Draft reconciliation and orphan cleanup
- Account lifecycle cancellation and recovery

- [x] **Step 1: Test scheduling integration RED**

Assert guide leaves prior analysis active; Camera preview reserves/checkpoints it; no valid video resumes it; valid recording promotion keeps it paused; foreground preparation completion starts the recorded Session even while UI is Home; background completion waits for foreground; priority completion resumes the prior Session.

- [x] **Step 2: Test crash and account recovery RED**

Valid Draft after kill becomes an unprocessed Home Session for its original account and never auto-analyzes; invalid Draft is removed; other accounts cannot see it; account deletion clears Drafts and guide state; logout does not clear guide state but prevents stale finalizer commits.

- [x] **Step 3: Test app transitions RED**

Cover the shared permission dialog in portrait, guide orientation, both locked landscape choices in fakes, Camera-to-black-to-portrait Upload `0.2s`, auto-stop toast after transition, Profile completion return, failed durable Close/discard recovery, and restoration of idle timer/orientation/audio session on every exit path.

- [x] **Step 4: Implement composition-root integration**

Wire dependencies once in `MainTabView`, keep current tab/navigation behavior, and make account/generation checks mandatory at every asynchronous commit point.

- [x] **Step 5: Run complete automated suite**

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' \
  -derivedDataPath /tmp/MavioCameraFull test \
  CODE_SIGNING_ALLOWED=NO
```

Then run simulator Debug build and Release `build-for-testing`. Require no new warnings in Camera-owned files. Commit Task 12.

### Task 13: Integrated Review and Deferred Device Matrix

**Files:**
- Review: all Camera-owned files and exact integration hunks from Tasks 1-12
- Update: `.superpowers/sdd/progress.md`

- [x] **Step 1: Independent specification review**

Map every bullet in `.superpowers/sdd/queued-ios-recording-video.md` to code and test evidence. Reject missing behavior, duplicated state machines, guessed visual values, stale callbacks, account leaks, waiting in Camera for finalization, or any reappearance of the album `importProgress` HUD.

- [x] **Step 2: Independent correctness review**

Inspect queue confinement, AVFoundation locking, audio-session cleanup, `CMTime` math, B-frame boundary handling, first-terminal-event arbitration, background task expiration, Session manifest compatibility, atomic file operations, and scheduler lease/reservation invariants.

- [x] **Step 3: Automated verification from a clean derived-data path**

Run the complete app and package tests, Debug build, Release build-for-testing, asset/plist audits, and simulator guide/Camera screenshot fixtures. Record exact command results.

- [x] **Step 4: Record the user-deferred device matrix**

Do not block Camera implementation or claim these checks passed. List as pending: both landscape directions, iPhone SE and notched device pixel audit, real permission combinations, exactly 512MiB behavior, static probe privacy indicators, 60 CBR -> 60 VBR -> 30 CBR -> 30 VBR fallback, real rear mic/AAC, start race, call/background/lock, low storage, thermal/system pressure/media reset, Stop-before-finishWriting, and kill/suspend manual Retry.

- [x] **Step 5: Final diff and scope audit**

Confirm unrelated dirty files remain intact, only Camera-specific hunks were staged/committed, network and Android behavior are untouched, and no required session remains running.

## Execution Order

Tasks are sequential at their integration boundaries. Within a task, a worker may parallelize read-only inspection or independent tests, but code ownership must stay disjoint. After every task: focused tests, diff inspection, independent review, corrections, then the next task. The main agent updates `.superpowers/sdd/progress.md` after each accepted gate.
