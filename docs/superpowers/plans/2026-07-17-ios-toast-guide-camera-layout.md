# iOS Toast, Guide Transition, and Camera Edge Layout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Match the approved Toast geometry and placement, keep landscape guide controls fixed while content crossfades, and apply the confirmed camera-side/non-camera-side edge spacing in both locked landscape orientations.

**Architecture:** Add a small pure presentation model for Toast geometry and a reusable SwiftUI Toast component, leaving existing visibility and queue ownership unchanged. Refactor the guide into independently rendered content and chrome layers driven by the existing transition state, then extend Camera viewport data with locked orientation so guide and Camera frames use the same explicit physical-edge policy.

**Tech Stack:** Swift 6, SwiftUI, UIKit hosting tests, XCTest, Xcode 16, iOS 17.

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens` on `codex/ui-design-tokens` and preserve all unrelated dirty-worktree changes.
- Implement test-first: each production behavior must be preceded by a focused failing test and an observed RED run.
- Toast card: height `36pt`, corner radius `6pt`, border `1pt rgba(255,255,255,0.05)`, fill `rgba(33,33,38,1)`, shadow `rgba(0,0,0,0.16)` offset `(0,8pt)` radius `16pt`.
- Toast content: `12pt` leading, `16 x 16pt` icon, `4pt` gap, Inter Regular `12pt` with fixed `16pt` line height, `12pt` trailing, one line.
- Default Toast bottom edge is exactly `34pt` above the physical screen bottom and ignores safe areas; failed Clips task-card placement uses an exact `8pt` vertical gap.
- Toast motion is opacity-only `.easeInOut(duration: 0.20)`, with no translation, scale, or spring; existing `2s` lifetime and event semantics remain unchanged.
- Guide page content crossfades for `0.25s easeInOut`; chrome does not move; all controls remain disabled for the full transition.
- Guide Close remains at physical left `24pt`; Skip remains at physical right `32pt`.
- Camera-aware Back, Next/final action, and record control use `16pt` from the camera-side safe-area edge and `32pt` from the non-camera physical edge.
- Camera idle and active states share the fixed `68 x 68pt` outer record-control frame.
- Do not change recording, analysis, Session scheduling, network, permission, or Toast queue semantics.

---

### Task 1: Shared Toast Presentation

**Files:**
- Create: `Mavio/Design/MavioToast.swift`
- Create: `Mavio/Assets.xcassets/icon_toast_success.imageset/Contents.json`
- Import: `Mavio/Assets.xcassets/icon_toast_success.imageset/icon_toast_success.png`
- Import: `Mavio/Assets.xcassets/icon_toast_success.imageset/icon_toast_success@2x.png`
- Import: `Mavio/Assets.xcassets/icon_toast_success.imageset/icon_toast_success@3x.png`
- Modify: `Mavio/Design/MavioUI.swift`
- Modify: `Mavio/App/MainTabView.swift`
- Test: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Produces: `enum MavioToastStyle { case warning, success }`.
- Produces: `struct MavioToastLayout` with exact constants plus `static func width(for textWidth: CGFloat) -> CGFloat`, `static func frame(screenSize: CGSize, textWidth: CGFloat, anchor: MavioToastAnchor = .screenBottom) -> CGRect`, and `static func frame(aboveTaskCard taskCardFrame: CGRect, textWidth: CGFloat) -> CGRect`.
- Produces: `struct MavioToastView: View` consuming `text: String` and `style: MavioToastStyle`.
- Consumes: `MavioUI.Typography.inter`, `MavioUI.Colors`, existing `icon_analysis_warning`, and the supplied `/Users/leoqin/Downloads/Frame_slices-8` images.

- [ ] **Step 1: Add failing tests for constants, intrinsic width, icon semantics, and both anchors**

```swift
func testToastLayoutMatchesApprovedGeometry() {
    XCTAssertEqual(MavioToastLayout.height, 36)
    XCTAssertEqual(MavioToastLayout.cornerRadius, 6)
    XCTAssertEqual(MavioToastLayout.iconSize, 16)
    XCTAssertEqual(MavioToastLayout.horizontalPadding, 12)
    XCTAssertEqual(MavioToastLayout.iconTextSpacing, 4)
    XCTAssertEqual(MavioToastLayout.fontSize, 12)
    XCTAssertEqual(MavioToastLayout.lineHeight, 16)
    XCTAssertEqual(MavioToastLayout.width(for: 100), 144)
}

func testToastDefaultAnchorIgnoresSafeArea() {
    let frame = MavioToastLayout.frame(
        screenSize: CGSize(width: 430, height: 932),
        textWidth: 100
    )
    XCTAssertEqual(frame.midX, 215)
    XCTAssertEqual(frame.maxY, 898)
}

func testToastFailedTaskAnchorUsesEightPointGap() {
    let taskCard = CGRect(x: 24, y: 700, width: 382, height: 80)
    let frame = MavioToastLayout.frame(aboveTaskCard: taskCard, textWidth: 100)
    XCTAssertEqual(frame.maxY, taskCard.minY - 8)
}

func testToastStylesUseSemanticAssets() {
    XCTAssertEqual(MavioToastStyle.warning.assetName, MavioUI.Assets.iconAnalysisWarning)
    XCTAssertEqual(MavioToastStyle.success.assetName, MavioUI.Assets.iconToastSuccess)
}
```

- [ ] **Step 2: Run the focused tests and verify RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -only-testing:MavioTests/MavioUITests
```

Expected: FAIL because `MavioToastLayout`, `MavioToastStyle`, and `iconToastSuccess` do not exist.

- [ ] **Step 3: Implement the pure layout/style model and import the supplied success asset**

```swift
enum MavioToastStyle: Equatable, Sendable {
    case warning
    case success

    var assetName: String {
        switch self {
        case .warning: MavioUI.Assets.iconAnalysisWarning
        case .success: MavioUI.Assets.iconToastSuccess
        }
    }
}

enum MavioToastLayout {
    static let height: CGFloat = 36
    static let cornerRadius: CGFloat = 6
    static let iconSize: CGFloat = 16
    static let horizontalPadding: CGFloat = 12
    static let iconTextSpacing: CGFloat = 4
    static let fontSize: CGFloat = 12
    static let lineHeight: CGFloat = 16
    static let screenBottomSpacing: CGFloat = 34
    static let taskCardSpacing: CGFloat = 8

    static func width(for textWidth: CGFloat) -> CGFloat {
        horizontalPadding + iconSize + iconTextSpacing + textWidth + horizontalPadding
    }
}
```

Copy the supplied `Frame.png`, `Frame@2x.png`, and `Frame@3x.png` into the semantic imageset and declare their `1x`, `2x`, and `3x` scales in `Contents.json`.

- [ ] **Step 4: Run focused tests and verify GREEN**

Run the Step 2 command. Expected: PASS.

- [ ] **Step 5: Add a failing UIKit hosting test for exact rendered style and one-line sizing**

```swift
func testToastViewLoadsWithFixedHeightAndSemanticIcon() {
    let host = UIHostingController(rootView: MavioToastView(text: "Recording Failed", style: .warning))
    host.view.frame = CGRect(x: 0, y: 0, width: 430, height: 100)
    host.view.layoutIfNeeded()
    XCTAssertNotNil(findImage(named: MavioUI.Assets.iconAnalysisWarning, in: host.view))
    XCTAssertEqual(MavioToastLayout.height, 36)
}
```

- [ ] **Step 6: Verify RED, implement `MavioToastView`, and replace MainTabView's top plain-text overlay**

The view uses one `HStack(spacing: 4)`, fixed `16 x 16pt` image, fixed-line-height Inter text, `12pt` horizontal padding, fixed `36pt` height, fill, inside border, and shadow. `MainTabView` uses a bottom-aligned physical-screen overlay with `.padding(.bottom, 34)` and preserves `RecordingIntegrationController.presentedToast` plus its existing timer.

- [ ] **Step 7: Run Toast and existing recording integration tests**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -only-testing:MavioTests/MavioUITests -only-testing:MavioTests/RecordingIntegrationTests
```

Expected: PASS with no changed lifetime or presentation-copy assertions.

- [ ] **Step 8: Commit Task 1 files only**

```bash
git add Mavio/Design/MavioToast.swift Mavio/Design/MavioUI.swift Mavio/App/MainTabView.swift Mavio/Assets.xcassets/icon_toast_success.imageset MavioTests/MavioUITests.swift
git commit -m "feat(ios): add shared bottom toast presentation"
```

---

### Task 2: Guide Content Crossfade with Fixed Chrome

**Files:**
- Modify: `Mavio/Features/Recording/RecordingFlow.swift`
- Modify: `Mavio/Features/Recording/RecordingFlowView.swift`
- Modify: `Mavio/Features/Recording/RecordingGuideView.swift`
- Modify: `MavioTests/RecordingFlowTests.swift`
- Modify: `MavioTests/RecordingGuideLayoutTests.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Produces: `RecordingGuideTransitionOpacities(outgoing: Double, incoming: Double)` and `RecordingGuideTransition.opacities(at:)`.
- Produces: focused `RecordingGuideContent` and `RecordingGuideChrome` views using the existing page copy/assets/layout functions.
- Consumes: existing `RecordingGuideTransition`, `RecordingGuidePage`, `RecordingFlow.isPageTransitioning`, and all existing callbacks.

- [ ] **Step 1: Replace horizontal-offset expectations with failing crossfade tests**

```swift
func testForwardGuideTransitionCrossfadesWithoutMovement() {
    let transition = RecordingGuideTransition(
        id: 1,
        fromPage: .tripod,
        toPage: .height,
        direction: .forward
    )
    XCTAssertEqual(transition.opacities(at: 0), .init(outgoing: 1, incoming: 0))
    XCTAssertEqual(transition.opacities(at: 0.5), .init(outgoing: 0.5, incoming: 0.5))
    XCTAssertEqual(transition.opacities(at: 1), .init(outgoing: 0, incoming: 1))
}

func testGuideChromeOpacityChangesMatchPageSemantics() {
    XCTAssertEqual(RecordingGuideChromeState(page: .tripod).backOpacity, 0)
    XCTAssertEqual(RecordingGuideChromeState(page: .height).backOpacity, 1)
    XCTAssertEqual(RecordingGuideChromeState(page: .zoom).skipOpacity, 1)
    XCTAssertEqual(RecordingGuideChromeState(page: .reminders).skipOpacity, 0)
}
```

- [ ] **Step 2: Run focused flow/layout tests and verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -only-testing:MavioTests/RecordingFlowTests -only-testing:MavioTests/RecordingGuideLayoutTests
```

Expected: FAIL because opacity and chrome-state APIs do not exist and old horizontal-offset assertions no longer match the approved behavior.

- [ ] **Step 3: Implement the pure opacity/chrome state models**

```swift
struct RecordingGuideTransitionOpacities: Equatable, Sendable {
    let outgoing: Double
    let incoming: Double
}

extension RecordingGuideTransition {
    func opacities(at progress: Double) -> RecordingGuideTransitionOpacities {
        let value = min(max(progress, 0), 1)
        return .init(outgoing: 1 - value, incoming: value)
    }
}
```

Remove the visual dependency on `RecordingGuideTransitionOffsets`; transition direction remains on the state object for navigation semantics.

- [ ] **Step 4: Run focused tests and verify GREEN for the pure models**

Run the Step 2 command. Expected: model tests PASS; hosting tests may remain RED until the view split is complete.

- [ ] **Step 5: Add failing hosting assertions that chrome identity/frame stays fixed while content changes**

Host a transitioning `RecordingFlowView`, identify Close/Back/Next/Skip by accessibility identifiers, advance transition progress to `0.5`, and assert unchanged frames while outgoing/incoming content both exist at `0.5` opacity. Assert the controls are disabled while `isPageTransitioning` is true.

- [ ] **Step 6: Split `RecordingGuideView` into content and chrome and render a ZStack crossfade**

`RecordingFlowView` renders outgoing and incoming `RecordingGuideContent` at the same frame and interpolated opacities. It renders exactly one `RecordingGuideChrome`, with Back and Skip/action elements crossfading in place according to source/destination semantics. Apply `.easeInOut(duration: 0.25)` and disable the chrome using the existing transition lock.

- [ ] **Step 7: Run flow, layout, and hosting tests**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -only-testing:MavioTests/RecordingFlowTests -only-testing:MavioTests/RecordingGuideLayoutTests -only-testing:MavioTests/MavioUITests
```

Expected: PASS; no tested guide element has a transition offset.

- [ ] **Step 8: Commit Task 2 files only**

```bash
git add Mavio/Features/Recording/RecordingFlow.swift Mavio/Features/Recording/RecordingFlowView.swift Mavio/Features/Recording/RecordingGuideView.swift MavioTests/RecordingFlowTests.swift MavioTests/RecordingGuideLayoutTests.swift MavioTests/MavioUITests.swift
git commit -m "fix(ios): crossfade recording guide content"
```

---

### Task 3: Orientation-Aware Guide and Camera Edge Frames

**Files:**
- Modify: `Mavio/Features/Recording/RecordingGuideLayout.swift`
- Modify: `Mavio/Features/Recording/CameraLayout.swift`
- Modify: `Mavio/Features/Recording/CameraView.swift`
- Modify: `MavioTests/RecordingGuideLayoutTests.swift`
- Modify: `MavioTests/CameraLayoutTests.swift`

**Interfaces:**
- Produces: one pure edge helper that resolves camera-side safe inset plus `16pt` or non-camera physical edge plus `32pt` from `RecordingLandscapeOrientation`.
- Changes: `CameraViewport` gains `landscapeOrientation: RecordingLandscapeOrientation` with a default preserving existing call sites where appropriate.
- Consumes: `RecordingGuideViewport.landscapeOrientation` and `CameraView`'s locked `viewportOverride.landscapeOrientation`.

- [ ] **Step 1: Add failing exact-frame tests for both landscape directions**

```swift
func testLandscapeRightUsesLeadingCameraSafeEdgeAndPhysicalTrailingEdge() {
    let viewport = RecordingGuideViewport(
        size: CGSize(width: 852, height: 393),
        safeArea: .init(top: 0, leading: 59, bottom: 21, trailing: 0),
        displayScale: 3,
        landscapeOrientation: .landscapeRight
    )
    XCTAssertEqual(RecordingGuideLayout.closeControlFrame(in: viewport).minX, 24)
    XCTAssertEqual(RecordingGuideLayout.backControlFrame(in: viewport).minX, 59 + 16)
    XCTAssertEqual(RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport).maxX, 852 - 32)
    XCTAssertEqual(RecordingGuideLayout.skipHitFrame(in: viewport).maxX, 852 - 32)
}

func testLandscapeLeftUsesPhysicalLeadingEdgeAndTrailingCameraSafeEdge() {
    let viewport = RecordingGuideViewport(
        size: CGSize(width: 852, height: 393),
        safeArea: .init(top: 0, leading: 0, bottom: 21, trailing: 59),
        displayScale: 3,
        landscapeOrientation: .landscapeLeft
    )
    XCTAssertEqual(RecordingGuideLayout.backControlFrame(in: viewport).minX, 32)
    XCTAssertEqual(RecordingGuideLayout.primaryControlFrame(for: .height, in: viewport).maxX, 852 - 59 - 16)
}
```

Add equivalent `CameraLayoutTests` for Close `minX == 24`, record trailing edge in both orientations, and identical record frames for `.idle` and `.active`.

- [ ] **Step 2: Run guide and Camera layout tests and verify RED**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -only-testing:MavioTests/RecordingGuideLayoutTests -only-testing:MavioTests/CameraLayoutTests
```

Expected: FAIL because current guide uses `32pt` on camera-safe sides, Close includes the safe inset, and Camera has no locked orientation.

- [ ] **Step 3: Implement the shared edge policy in guide layout**

```swift
private static let cameraSafeEdgeSpacing: CGFloat = 16
private static let nonCameraScreenEdgeSpacing: CGFloat = 32

static func closeControlFrame(in viewport: RecordingGuideViewport) -> CGRect {
    CGRect(x: 24, y: closeSafeTop, width: closeControlSize, height: closeControlSize)
}
```

Resolve Back and primary frames explicitly from `viewport.landscapeOrientation`; never add a safe inset on the non-camera side. Resolve Skip from the physical right edge only.

- [ ] **Step 4: Extend Camera viewport and apply the same exact edge rule**

```swift
struct CameraViewport: Equatable, Sendable {
    let size: CGSize
    let safeArea: CameraSafeArea
    let landscapeOrientation: RecordingLandscapeOrientation
}
```

`CameraView.cameraViewport` forwards the locked orientation. `CameraLayout.closeControlFrame` uses physical `x = 24`; `recordControlFrame` uses camera-safe `16pt` on the camera side and physical `32pt` on the non-camera side.

- [ ] **Step 5: Run guide and Camera layout tests and verify GREEN**

Run the Step 2 command. Expected: PASS for both landscape directions and both record visual states.

- [ ] **Step 6: Run hosted Camera/guide regressions**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -only-testing:MavioTests/CameraLayoutTests -only-testing:MavioTests/RecordingGuideLayoutTests -only-testing:MavioTests/MavioUITests
```

Expected: PASS with no overlap assertions failing on `812 x 375` or `667 x 375` fixtures.

- [ ] **Step 7: Commit Task 3 files only**

```bash
git add Mavio/Features/Recording/RecordingGuideLayout.swift Mavio/Features/Recording/CameraLayout.swift Mavio/Features/Recording/CameraView.swift MavioTests/RecordingGuideLayoutTests.swift MavioTests/CameraLayoutTests.swift
git commit -m "fix(ios): honor landscape camera edge spacing"
```

---

### Task 4: Integrated Verification and Review

**Files:**
- Modify only if a failing regression proves an integration defect in Task 1-3 files.
- Test: all affected `MavioTests` suites.

**Interfaces:**
- Consumes: `MavioToastView`, fixed-guide chrome/content rendering, and orientation-aware frame APIs from Tasks 1-3.
- Produces: verified branch state and review evidence; no new feature surface.

- [ ] **Step 1: Run the combined affected suite**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/MavioUITests \
  -only-testing:MavioTests/RecordingIntegrationTests \
  -only-testing:MavioTests/RecordingFlowTests \
  -only-testing:MavioTests/RecordingGuideLayoutTests \
  -only-testing:MavioTests/CameraLayoutTests
```

Expected: PASS.

- [ ] **Step 2: Build the application for the selected physical device without launching it**

```bash
xcodebuild build -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS,id=00008130-000959D20C43001C' -derivedDataPath /tmp/MavioCapabilityProbe
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Check diff hygiene**

```bash
git diff --check
git status --short
```

Expected: no whitespace errors; only intentional Task 1-3 files plus the user's pre-existing unrelated modifications remain.

- [ ] **Step 4: Run task-level and broad code review gates**

Generate review packages from each task base commit and from the branch merge-base, then require no unresolved Critical or Important findings. Any fix must rerun the focused covering test before re-review.

- [ ] **Step 5: Record final verification evidence**

Append the exact test/build commands, pass counts, commit range, and any residual manual visual-verification requirement to `.superpowers/sdd/progress.md` without altering product code.

