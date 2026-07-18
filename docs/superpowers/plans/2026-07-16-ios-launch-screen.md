# iOS Launch Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a pixel-consistent native iOS LaunchScreen and one-time SwiftUI launch overlay using the approved Lanhu background and complete logo, with a perceptible 600 ms minimum SwiftUI display interval.

**Architecture:** A static storyboard owns the pre-SwiftUI cold-start frame. `LaunchScreenView` renders the same asset composition in SwiftUI, while a process-scoped `LaunchPresentationGate` owns one unstructured task that concurrently awaits the next MainActor turn and an injected 600 ms monotonic async wait, then removes the overlay without animation and leaves `ContentView` routing untouched. The gate-owned task is independent of SwiftUI `.task` caller cancellation.

**Tech Stack:** Swift 5, SwiftUI, UIKit launch storyboard, XCTest, Xcode asset catalogs, iOS 17+

## Global Constraints

- Work only in `/Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens-next-fix` on its current branch; do not create another worktree or switch branches.
- iOS only. Do not modify Android or add network behavior.
- Reuse `login_registration_background`; do not add a duplicate launch background asset.
- Use the complete Lanhu logo image as `launch_volosophy_logo` with exact 154×112, 308×224, and 462×336 pixel renditions.
- Render the logo at exactly 154 pt × 112 pt, centered at `(fullScreenWidth / 2, fullScreenHeight / 2 - 40)` in portrait and landscape; do not use safe-area center geometry.
- Both layers use fixed dark visuals, black fallback, aspect-fill clipped full-screen background, and real system status/Home Indicator UI.
- Native LaunchScreen and SwiftUI overlay must be visually identical.
- The SwiftUI overlay appears once per application process, never resets on foreground resume, remains visible for at least 600 ms from its mounted presentation task, contains no blocking wait/timer/network readiness, and exits with no animation.
- Do not change `ContentView`, authentication state, or auth/main route selection.
- No remote Lanhu URL may be committed anywhere in the repository.
- Implement every task RED → GREEN → REFACTOR, commit only task files, and record exact test evidence.

## Execution status

Tasks 1–3 are already implemented and independently reviewed in commits `c8f8ec0` through `6f335c2`. Execute only Task 4 for the newly approved 600 ms behavior, then repeat the complete final verification and physical-device acceptance.

---

### Task 1: Native launch resources and target configuration

**Files:**
- Create: `Mavio/Assets.xcassets/launch_volosophy_logo.imageset/Contents.json`
- Create: `Mavio/Assets.xcassets/launch_volosophy_logo.imageset/launch_volosophy_logo.png`
- Create: `Mavio/Assets.xcassets/launch_volosophy_logo.imageset/launch_volosophy_logo@2x.png`
- Create: `Mavio/Assets.xcassets/launch_volosophy_logo.imageset/launch_volosophy_logo@3x.png`
- Create: `Mavio/LaunchScreen.storyboard`
- Modify: `Mavio/Info-Debug.plist`
- Modify: `Mavio.xcodeproj/project.pbxproj`
- Create: `MavioTests/LaunchScreenConfigurationTests.swift`

**Interfaces:**
- Consumes: existing `login_registration_background.imageset`; approved non-committed Lanhu download mapping supplied in the task brief.
- Produces: compiled `launch_volosophy_logo`, compiled `LaunchScreen.storyboard`, Debug and Release launch-screen configuration.

- [ ] **Step 1: Write failing configuration and asset tests**

Create `LaunchScreenConfigurationTests` that:

```swift
import Foundation
import ImageIO
import XCTest

final class LaunchScreenConfigurationTests: XCTestCase {
    private let logoName = "launch_volosophy_logo"

    func testLaunchLogoDeclaresExactIOSScalesAndPixelSizes() throws {
        let imageSet = repositoryRoot
            .appendingPathComponent("Mavio/Assets.xcassets")
            .appendingPathComponent("\(logoName).imageset")
        let contents = try Data(contentsOf: imageSet.appendingPathComponent("Contents.json"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: contents) as? [String: Any])
        let images = try XCTUnwrap(catalog["images"] as? [[String: String]])
        let expected = [
            ("launch_volosophy_logo.png", "1x", 154, 112),
            ("launch_volosophy_logo@2x.png", "2x", 308, 224),
            ("launch_volosophy_logo@3x.png", "3x", 462, 336)
        ]

        for (filename, scale, width, height) in expected {
            let rendition = try XCTUnwrap(images.first { $0["scale"] == scale })
            XCTAssertEqual(rendition["idiom"], "universal")
            XCTAssertEqual(rendition["filename"], filename)
            let source = try XCTUnwrap(
                CGImageSourceCreateWithURL(imageSet.appendingPathComponent(filename) as CFURL, nil)
            )
            let properties = try XCTUnwrap(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            )
            XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, width)
            XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, height)
        }
    }

    func testLaunchStoryboardUsesSharedBackgroundAndExactFullScreenConstraints() throws {
        let source = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio/LaunchScreen.storyboard"),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains("image=\"login_registration_background\""))
        XCTAssertTrue(source.contains("image=\"launch_volosophy_logo\""))
        XCTAssertTrue(source.contains("contentMode=\"scaleAspectFill\""))
        XCTAssertTrue(source.contains("clipsSubviews=\"YES\""))
        for identifier in [
            "launch-background-top", "launch-background-leading",
            "launch-background-trailing", "launch-background-bottom",
            "launch-logo-width", "launch-logo-height",
            "launch-logo-center-x", "launch-logo-center-y"
        ] {
            XCTAssertTrue(source.contains("identifier=\"\(identifier)\""), identifier)
        }
        XCTAssertTrue(source.contains("constant=\"154\" identifier=\"launch-logo-width\""))
        XCTAssertTrue(source.contains("constant=\"112\" identifier=\"launch-logo-height\""))
        XCTAssertTrue(source.contains("constant=\"-40\" identifier=\"launch-logo-center-y\""))
        XCTAssertFalse(source.localizedCaseInsensitiveContains("home indicator"))
        XCTAssertFalse(source.contains("image=\"status_bar"))
    }

    func testDebugAndReleaseReferenceCompiledLaunchStoryboardAndLightStatusBar() throws {
        let debugData = try Data(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio/Info-Debug.plist")
        )
        let debug = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: debugData, format: nil) as? [String: Any]
        )
        XCTAssertEqual(debug["UILaunchStoryboardName"] as? String, "LaunchScreen")
        XCTAssertEqual(debug["UIStatusBarStyle"] as? String, "UIStatusBarStyleLightContent")

        let project = try String(
            contentsOf: repositoryRoot.appendingPathComponent("Mavio.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        let releaseStart = try XCTUnwrap(project.range(of: "A10000000000000000000019 /* Release */ = {"))
        let releaseSettings = String(project[releaseStart.lowerBound...].prefix(2600))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_UILaunchStoryboardName = LaunchScreen;"))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleLightContent;"))
        XCTAssertTrue(releaseSettings.contains("INFOPLIST_KEY_UILaunchScreen_Generation = NO;"))
    }

    func testLaunchReusesOnlyLoginRegistrationBackground() throws {
        let assets = repositoryRoot.appendingPathComponent("Mavio/Assets.xcassets")
        let names = try FileManager.default.contentsOfDirectory(atPath: assets.path)
        XCTAssertEqual(names.filter { $0 == "login_registration_background.imageset" }.count, 1)
        XCTAssertTrue(names.filter {
            $0.localizedCaseInsensitiveContains("launch") &&
            $0.localizedCaseInsensitiveContains("background")
        }.isEmpty)
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
```

- [ ] **Step 2: Run tests and verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchScreenConfigurationTests
```

Expected: FAIL because `launch_volosophy_logo.imageset`, `LaunchScreen.storyboard`, and launch-screen configuration do not exist.

- [ ] **Step 3: Download and verify the approved logo renditions**

Use macOS `curl` with the required Lanhu Referer header and the exact three approved URLs from the non-committed task brief. Write only to the new imageset filenames. Verify with:

```bash
sips -g pixelWidth -g pixelHeight \
  Mavio/Assets.xcassets/launch_volosophy_logo.imageset/*.png
```

Expected sizes: 154×112, 308×224, 462×336. Record SHA-256 for the downloaded response and final file for each scale and prove each pair matches. Do not commit the remote URLs or a download script.

- [ ] **Step 4: Add the asset catalog metadata**

Create a universal three-scale `Contents.json` mapping the filenames exactly:

```json
{
  "images" : [
    { "filename" : "launch_volosophy_logo.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "launch_volosophy_logo@2x.png", "idiom" : "universal", "scale" : "2x" },
    { "filename" : "launch_volosophy_logo@3x.png", "idiom" : "universal", "scale" : "3x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
```

- [ ] **Step 5: Add the static storyboard**

Create a valid iOS launch storyboard with a single initial view controller. Use:

- fixed black/dark root background;
- background `UIImageView` with `login_registration_background`, `scaleAspectFill`, clipping enabled, and constraints to all four root-view edges;
- foreground `UIImageView` with `launch_volosophy_logo`, `scaleAspectFit`, width 154, height 112, center X to root, center Y to root with constant -40;
- no authored status bar or Home Indicator content.

Give constraints stable identifiers so the test checks semantics rather than incidental storyboard object ids.

- [ ] **Step 6: Configure Debug and Release launch metadata**

In `Mavio/Info-Debug.plist`, replace the empty generated-launch dictionary with `UILaunchStoryboardName = LaunchScreen` and add the minimal light status-bar bootstrap key required for the native launch frame.

In both target build configurations, disable automatic launch-screen generation when a custom storyboard is used. For Release's generated plist, inject `UILaunchStoryboardName = LaunchScreen` and the corresponding light status-bar bootstrap value. Preserve all unrelated build settings and do not globally force app dark mode.

- [ ] **Step 7: Verify GREEN and generic build**

Run the focused test from Step 2, then:

```bash
xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

Expected: focused tests PASS and generic simulator build exits 0.

- [ ] **Step 8: Re-run `git diff --check`, self-review, and commit**

```bash
git add Mavio/Assets.xcassets/launch_volosophy_logo.imageset \
  Mavio/LaunchScreen.storyboard Mavio/Info-Debug.plist \
  Mavio.xcodeproj/project.pbxproj MavioTests/LaunchScreenConfigurationTests.swift
git commit -m "feat(ios): add native launch screen"
```

---

### Task 2: Pixel-matched SwiftUI launch view

**Files:**
- Create: `Mavio/App/LaunchScreenView.swift`
- Modify: `Mavio/Design/MavioUI.swift`
- Create: `MavioTests/LaunchScreenViewTests.swift`

**Interfaces:**
- Consumes: Task 1 assets `login_registration_background` and `launch_volosophy_logo`.
- Produces: `LaunchScreenView`, `LaunchScreenView.Metrics.logoSize`, `LaunchScreenView.Metrics.logoCenter(in:)`, and `MavioUI.Assets.launchVolosophyLogo` for Task 3.

- [ ] **Step 1: Write failing layout and wiring tests**

Create tests equivalent to:

```swift
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class LaunchScreenViewTests: XCTestCase {
    func testMetricsUseFullScreenCenterMinusFortyAcrossOrientations() {
        XCTAssertEqual(LaunchScreenView.Metrics.logoSize, CGSize(width: 154, height: 112))
        XCTAssertEqual(
            LaunchScreenView.Metrics.logoCenter(in: CGSize(width: 375, height: 812)),
            CGPoint(x: 187.5, y: 366)
        )
        XCTAssertEqual(
            LaunchScreenView.Metrics.logoCenter(in: CGSize(width: 430, height: 932)),
            CGPoint(x: 215, y: 426)
        )
        XCTAssertEqual(
            LaunchScreenView.Metrics.logoCenter(in: CGSize(width: 812, height: 375)),
            CGPoint(x: 406, y: 147.5)
        )
    }

    func testLaunchViewUsesSharedBackgroundCompleteLogoAndExactFrames() throws {
        XCTAssertEqual(MavioUI.Assets.launchVolosophyLogo, "launch_volosophy_logo")
        XCTAssertEqual(
            UIImage(named: MavioUI.Assets.launchVolosophyLogo)?.size,
            CGSize(width: 154, height: 112)
        )
        let source = try launchSource()
        XCTAssertTrue(source.contains("Image(MavioUI.Assets.loginRegistrationBackground)"))
        XCTAssertTrue(source.contains(".scaledToFill()"))
        XCTAssertTrue(source.contains(".clipped()"))
        XCTAssertTrue(source.contains(".ignoresSafeArea()"))
        XCTAssertTrue(source.contains("Image(MavioUI.Assets.launchVolosophyLogo)"))
        XCTAssertTrue(source.contains(".scaledToFit()"))
        XCTAssertTrue(source.contains("Metrics.logoSize.width"))
        XCTAssertTrue(source.contains("Metrics.logoSize.height"))
        XCTAssertTrue(source.contains(".position(Metrics.logoCenter(in: geometry.size))"))
        XCTAssertTrue(source.contains(".preferredColorScheme(.dark)"))
        XCTAssertFalse(source.contains("safeAreaInsets"))
    }

    @MainActor
    func testLaunchViewHostsAtApprovedPortraitAndLandscapeSizes() {
        for size in [CGSize(width: 375, height: 812), CGSize(width: 812, height: 375)] {
            let controller = UIHostingController(rootView: LaunchScreenView())
            controller.view.frame = CGRect(origin: .zero, size: size)
            controller.loadViewIfNeeded()
            controller.view.layoutIfNeeded()
            XCTAssertEqual(controller.view.bounds.size, size)
        }
    }

    private func launchSource() throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent("Mavio/App/LaunchScreenView.swift"),
            encoding: .utf8
        )
    }
}
```

- [ ] **Step 2: Run tests and verify RED**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchScreenViewTests
```

Expected: FAIL because `LaunchScreenView` and `MavioUI.Assets.launchVolosophyLogo` do not exist.

- [ ] **Step 3: Add the semantic asset token and minimal view**

Add:

```swift
static let launchVolosophyLogo = "launch_volosophy_logo"
```

Implement `LaunchScreenView` with:

```swift
struct LaunchScreenView: View {
    enum Metrics {
        static let logoSize = CGSize(width: 154, height: 112)
        static let logoCenterYOffset: CGFloat = -40

        static func logoCenter(in screenSize: CGSize) -> CGPoint {
            CGPoint(
                x: screenSize.width / 2,
                y: screenSize.height / 2 + logoCenterYOffset
            )
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()
                Image(MavioUI.Assets.loginRegistrationBackground)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .ignoresSafeArea()
                Image(MavioUI.Assets.launchVolosophyLogo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.logoSize.width, height: Metrics.logoSize.height)
                    .position(Metrics.logoCenter(in: geometry.size))
            }
        }
        .preferredColorScheme(.dark)
    }
}
```

Follow the existing project formatting and do not add loading UI, accessibility overrides, dependencies, or alternate orientation layouts.

- [ ] **Step 4: Verify GREEN, refactor only names/duplication, and commit**

Run the focused test from Step 2 and `git diff --check`, then:

```bash
git add Mavio/App/LaunchScreenView.swift Mavio/Design/MavioUI.swift \
  MavioTests/LaunchScreenViewTests.swift
git commit -m "feat(ios): add SwiftUI launch view"
```

---

### Task 3: One-time process launch gate

**Status:** Completed baseline. Task 4 intentionally supersedes this task's original zero-delay timing behavior while preserving its process-scoped and animation-free behavior.

**Files:**
- Create: `Mavio/App/LaunchPresentationGate.swift`
- Modify: `Mavio/App/MavioApp.swift`
- Create: `MavioTests/LaunchPresentationGateTests.swift`
- Do not modify: `Mavio/App/ContentView.swift`

**Interfaces:**
- Consumes: `LaunchScreenView` from Task 2 and the unchanged `ContentView` route hierarchy.
- Produces: a process-scoped observable gate used by `MavioApp` to show the SwiftUI overlay once.

- [ ] **Step 1: Write failing gate and root-wiring tests**

Create tests equivalent to:

```swift
import XCTest
@testable import Mavio

@MainActor
final class LaunchPresentationGateTests: XCTestCase {
    func testGateStartsPresentedAndConsumesOnlyOnceOnNextMainActorTurn() async {
        let gate = LaunchPresentationGate()
        XCTAssertTrue(gate.isPresented)
        await gate.dismissAfterFirstFrame()
        XCTAssertFalse(gate.isPresented)
        await gate.dismissAfterFirstFrame()
        XCTAssertFalse(gate.isPresented)
    }

    func testRootWiringKeepsContentViewBehindLaunchOverlayWithoutDelayOrSceneReset() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let app = try String(
            contentsOf: root.appendingPathComponent("Mavio/App/MavioApp.swift"),
            encoding: .utf8
        )
        let gate = try String(
            contentsOf: root.appendingPathComponent("Mavio/App/LaunchPresentationGate.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(app.contains("@StateObject"))
        XCTAssertTrue(app.contains("ContentView()"))
        XCTAssertTrue(app.contains("if launchGate.isPresented"))
        XCTAssertTrue(app.contains("LaunchScreenView()"))
        XCTAssertTrue(app.contains("await launchGate.dismissAfterFirstFrame()"))
        XCTAssertTrue(gate.contains("await Task.yield()"))
        XCTAssertTrue(gate.contains("transaction.disablesAnimations = true"))
        for forbidden in ["sleep", "asyncAfter", "Timer", "DispatchQueue", "scenePhase", "URLSession"] {
            XCTAssertFalse(app.contains(forbidden) || gate.contains(forbidden), forbidden)
        }
        XCTAssertFalse(app.contains(".transition("))
    }
}
```

- [ ] **Step 2: Run tests and verify RED**

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchPresentationGateTests
```

Expected: FAIL because `LaunchPresentationGate` and root overlay wiring do not exist.

- [ ] **Step 3: Implement the minimal process-scoped gate**

Implement a `@MainActor final class LaunchPresentationGate: ObservableObject` that:

- exposes `@Published private(set) var isPresented = true`;
- makes repeated dismissal calls no-ops after the first schedule;
- awaits exactly `Task.yield()` before dismissal;
- changes `isPresented` inside a `Transaction(animation: nil)` with `disablesAnimations = true`;
- contains no clock, duration, timer, network dependency, or scene lifecycle reset.

- [ ] **Step 4: Wire the gate at the App root**

In `MavioApp`, add one `@StateObject` gate. Within `WindowGroup`, always construct `ContentView()` and conditionally layer `LaunchScreenView()` above it. Trigger `dismissAfterFirstFrame()` from a `.task`. Do not add a transition and do not modify `ContentView.swift`.

- [ ] **Step 5: Verify GREEN and existing route/UI coverage**

Run the focused test from Step 2, then:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchPresentationGateTests \
  -only-testing:MavioTests/LaunchScreenViewTests \
  -only-testing:MavioTests/LaunchScreenConfigurationTests \
  -only-testing:MavioTests/MavioUITests
```

Expected: all selected tests PASS. This suite covers launch-root and main-view construction, but it does not directly assert both `ContentView`'s auth branch and its debug-main environment branch.

- [ ] **Step 6: Re-run `git diff --check`, self-review, and commit**

```bash
git add Mavio/App/LaunchPresentationGate.swift Mavio/App/MavioApp.swift \
  MavioTests/LaunchPresentationGateTests.swift
git commit -m "feat(ios): bridge launch screen to app root"
```

---

### Task 4: Final-review remediation for durable timing and source provenance

**Files:**
- Modify: `Mavio/App/LaunchPresentationGate.swift`
- Modify: `MavioTests/LaunchPresentationGateTests.swift`
- Modify: `MavioTests/LaunchScreenConfigurationTests.swift`
- Modify: `Scripts/verify-ios-launch-products.sh`
- Modify: `docs/superpowers/specs/2026-07-13-clip-delete-confirmation-design.md`
- Modify: `docs/superpowers/specs/2026-07-14-ios-photo-picker-analysis-scheduling-feedback-design.md`
- Modify: `docs/superpowers/plans/2026-07-16-ios-launch-screen.md`
- Do not modify: `Mavio/App/MavioApp.swift`
- Do not modify: `Mavio/App/ContentView.swift`

**Interfaces:**
- Consumes: the existing `LaunchRootView` call to `await launchGate.dismissAfterFirstFrame()` and the current process-scoped presentation state.
- Produces: one gate-stored `Task<Void, Never>` that owns the existing concurrent next-turn and minimum-display waits, a fast simulator-safe source-tree check, and an authoritative Git-tracked-file guard in the product verifier.

- [ ] **Step 1: Add a failing caller-cancellation timing test**

Add a deterministic test that constructs the gate with separate controllable next-turn and minimum-wait probes. Make the minimum-wait probe resume when its executing task is cancelled so it models the production sleep's cancellation behavior. Start dismissal in a caller task, wait until both probes have suspended, cancel the caller, and release only the next-turn probe.

Assert that cancellation does not publish `false` and the gate remains presented. Then release the minimum-wait probe and assert exactly one `false` publication and exactly one invocation of each probe. Keep both existing wait-order tests, the real `LaunchRootView` snapshot tests, and the no-animation/source assertions.

- [ ] **Step 2: Run the focused tests and verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -derivedDataPath /tmp/mavio-launch-final-cancellation-red \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchPresentationGateTests
```

Expected: FAIL because cancelling the structured caller cancels its child minimum wait; after the next-turn probe is released, the current implementation publishes `false` before the test releases the minimum wait. The failure must be behavioral, not a compile error.

- [ ] **Step 3: Move dismissal work into one gate-owned task**

Replace the Boolean scheduling flag with a stored unstructured task:

```swift
private var dismissalTask: Task<Void, Never>?

func dismissAfterFirstFrame() async {
    guard dismissalTask == nil else { return }

    let task = Task { @MainActor in
        async let firstFrameReady: Void = nextTurn()
        async let minimumDisplayElapsed: Void = minimumDisplayWait()
        _ = await (firstFrameReady, minimumDisplayElapsed)

        // Preserve the existing animation-disabled transaction here.
    }
    dismissalTask = task
    await task.value
}
```

The unstructured task must be owned by the process-scoped gate so SwiftUI caller cancellation cannot cancel it. The first caller still awaits that task to preserve the method's completion semantics. Preserve the production `Task.sleep(for: .milliseconds(600))`, injected instant/probe waits, exactly one scheduled dismissal, concurrent waits, exactly one `false` publication, and the existing animation-disabled transaction. Do not add a clock framework, timer, dispatch queue, scene-phase reset, transition, network readiness, or routing change.

- [ ] **Step 4: Run the complete gate suite and verify GREEN**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -derivedDataPath /tmp/mavio-launch-final-cancellation-green \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchPresentationGateTests
```

Expected: all gate tests PASS. The first caller remains suspended until the gate-owned task completes, while cancelling that caller does not cancel the gate-owned work.

- [ ] **Step 5: Add the fast source-tree scan and verifier-wiring test**

In `LaunchScreenConfigurationTests`, recursively scan UTF-8 source-tree files under `repositoryRoot`, including tracked dot-directories such as `.github` while explicitly excluding `.git` and ignored `.superpowers` artifacts. Construct the forbidden remote prefixes from string pieces so the test source does not contain the live URL it rejects. Match only literal Lanhu app/asset-host URL prefixes; do not reject command examples containing regex text such as `https://.*lanhu`.

This XCTest is a fast simulator-safe check only: filesystem enumeration cannot distinguish committed files from untracked files. Also assert by source inspection that `Scripts/verify-ios-launch-products.sh` contains the authoritative Git-tracked guard; do not launch `Process` or `NSTask` from the iOS test target.

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -derivedDataPath /tmp/mavio-launch-final-url-scan-red \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchScreenConfigurationTests
```

Expected before URL cleanup: FAIL and name both committed design specs listed in this task's file scope. After cleanup but before the product-script guard, the verifier-wiring assertion remains RED.

- [ ] **Step 6: Add and prove the authoritative Git-tracked guard**

Create a temporary `.github` file containing a live forbidden URL, stage it so Git treats it as tracked, and run the current product verifier inside a wrapper that fails if the verifier exits 0. Expected RED: both products verify and the wrapper reports that the tracked hidden fixture was incorrectly accepted.

At the start of `Scripts/verify-ios-launch-products.sh`, before either build, add one `git grep` guard over tracked working-tree files. Build the extended-regex pattern from separate scheme/app-host/asset-host variables so the command does not match its own source. Include every tracked path with no pathspec exclusions, including force-added content under otherwise ignored directories; ignore binary files and print every matching path before exiting 1. Treat `git grep` exit 1 as the clean no-match result and any higher exit as an infrastructure failure.

Re-run the verifier with the staged hidden fixture inside a wrapper that expects exit 1 and asserts the output names the fixture. Expected GREEN: the verifier rejects the fixture before building. Then fully unstage and remove the temporary fixture, and verify it is absent from both the index and worktree.

- [ ] **Step 7: Replace live URLs with durable provenance and verify GREEN**

Replace each remote URL in the two specs with its already-present opaque project/design identifiers and human-readable Lanhu design name. Preserve useful provenance and do not alter the approved launch product specification.

Re-run `LaunchScreenConfigurationTests`, then confirm there are no real remote Lanhu prefixes:

```bash
rg -n 'https://(lanhuapp\.com|lanhu-oss)' . --hidden \
  -g '!.git/**' -g '!.superpowers/**'
```

Expected: configuration tests PASS; `rg` exits 1 with no matches.

- [ ] **Step 8: Run final verification, scope checks, and commit**

Run the selected launch regression suite from the final verification section, then:

```bash
Scripts/verify-ios-launch-products.sh
git diff --check
git diff --name-only c00b9b4
git diff --exit-code c00b9b4 -- Mavio/App/MavioApp.swift Mavio/App/ContentView.swift
```

Document the routing Minor as non-blocking: `MavioApp.swift` and `ContentView.swift` remain byte-identical to `c00b9b4`, and source wiring plus launch-root snapshots remain present. The current tests do not directly exercise both `ContentView` auth/debug route branches, so do not claim that they do. Do not add a test-only production API or brittle auth/main pixel-equality assertion.

Commit only the gate and tests, the two URL-cleanup specs, and this corrected plan.

---

## Final verification after all reviewed tasks

Run fresh:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchScreenConfigurationTests \
  -only-testing:MavioTests/LaunchScreenViewTests \
  -only-testing:MavioTests/LaunchPresentationGateTests \
  -only-testing:MavioTests/MavioUITests

xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO

Scripts/verify-ios-launch-products.sh
```

Then inspect the built app's effective Info.plist and compiled storyboard, re-check PNG dimensions and hashes against the approved non-committed responses, and confirm the repository contains no Lanhu URL or duplicate background.

Cold-boot and capture:

- `Mavio Task5 Review 13 mini` (375×812 logical screen);
- `iPhone 17 Pro Max` or another larger full-screen simulator;
- landscape on an allowed simulator orientation.

Compare native launch and first SwiftUI frame for background crop, 154×112 logo size, center `(width/2, height/2-40)`, and absence of flashes or transitions. If Leo's iPhone appears in `xcrun xctrace list devices`, build/sign/install and cold-launch there for human visual acceptance.

For the approved timing change, also reinstall the signed Debug app on Leo's iPhone, terminate the existing `com.mavio.green` process, cold-launch it, and have the user confirm that the logo is perceptible without making startup feel sluggish.
