# iOS Launch Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a pixel-consistent native iOS LaunchScreen and one-time SwiftUI launch overlay using the approved Lanhu background and complete logo, with a perceptible 600 ms minimum SwiftUI display interval.

**Architecture:** A static storyboard owns the pre-SwiftUI cold-start frame. `LaunchScreenView` renders the same asset composition in SwiftUI, while a process-scoped `LaunchPresentationGate` concurrently awaits the next MainActor turn and an injected 600 ms monotonic async wait, then removes the overlay without animation and leaves `ContentView` routing untouched.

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

Expected: all selected tests PASS and existing auth/main view construction remains green.

- [ ] **Step 6: Re-run `git diff --check`, self-review, and commit**

```bash
git add Mavio/App/LaunchPresentationGate.swift Mavio/App/MavioApp.swift \
  MavioTests/LaunchPresentationGateTests.swift
git commit -m "feat(ios): bridge launch screen to app root"
```

---

### Task 4: Enforce the approved 600 ms minimum display interval

**Files:**
- Modify: `Mavio/App/LaunchPresentationGate.swift`
- Modify: `MavioTests/LaunchPresentationGateTests.swift`
- Do not modify: `Mavio/App/MavioApp.swift`
- Do not modify: `Mavio/App/ContentView.swift`

**Interfaces:**
- Consumes: the existing `LaunchRootView` call to `await launchGate.dismissAfterFirstFrame()` and the current process-scoped presentation state.
- Produces: `LaunchPresentationGate.MinimumDisplayWait`, an injectable `minimumDisplayWait` initializer dependency, and a production default that suspends asynchronously for exactly 600 ms.

- [ ] **Step 1: Replace the zero-delay assertion with failing two-condition timing tests**

Update `LaunchPresentationGateTests` so the gate is constructed with separate controllable probes:

```swift
let nextTurnScheduled = expectation(description: "next turn scheduled")
let minimumWaitScheduled = expectation(description: "minimum wait scheduled")
let nextTurnProbe = SuspensionProbe(onSuspend: nextTurnScheduled.fulfill)
let minimumWaitProbe = SuspensionProbe(onSuspend: minimumWaitScheduled.fulfill)
let gate = LaunchPresentationGate(
    nextTurn: nextTurnProbe.suspend,
    minimumDisplayWait: minimumWaitProbe.suspend
)
```

Add one test that starts `dismissAfterFirstFrame()`, waits for both probes to suspend, releases only `nextTurnProbe`, and verifies `isPresented` remains `true` until `minimumWaitProbe` is released. Add a second test that releases only `minimumWaitProbe` first and verifies `isPresented` remains `true` until `nextTurnProbe` is released. In both tests, assert the gate publishes exactly one `false` value and repeated dismissal calls do not schedule either probe again.

Update the source-wiring assertion to require:

```swift
XCTAssertTrue(gate.contains("Task.sleep(for: .milliseconds(600))"))
XCTAssertTrue(gate.contains("async let"))
for forbidden in ["asyncAfter", "Timer", "DispatchQueue", "scenePhase", "URLSession"] {
    XCTAssertFalse(app.contains(forbidden) || gate.contains(forbidden), forbidden)
}
```

Keep the existing real `LaunchRootView` snapshot tests and animation assertions.

- [ ] **Step 2: Run the focused tests and verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -derivedDataPath /tmp/mavio-launch-600ms-red \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchPresentationGateTests
```

Expected: FAIL at compile time because `LaunchPresentationGate` has no `minimumDisplayWait` initializer parameter, proving the new timing requirement is not implemented yet.

- [ ] **Step 3: Implement the minimal injected async wait**

Extend `LaunchPresentationGate` with:

```swift
typealias MinimumDisplayWait = @MainActor () async -> Void

private let minimumDisplayWait: MinimumDisplayWait

init(
    nextTurn: @escaping NextTurn = { await Task.yield() },
    minimumDisplayWait: @escaping MinimumDisplayWait = {
        try? await Task.sleep(for: .milliseconds(600))
    }
) {
    self.nextTurn = nextTurn
    self.minimumDisplayWait = minimumDisplayWait
}
```

After the existing once-only guard, start both waits together and require both to finish before the existing no-animation transaction:

```swift
async let firstFrameReady: Void = nextTurn()
async let minimumDisplayElapsed: Void = minimumDisplayWait()
_ = await (firstFrameReady, minimumDisplayElapsed)
```

Do not add a timer, dispatch queue, scene-phase reset, transition, network readiness, or any change to app routing.

- [ ] **Step 4: Run focused GREEN tests and the launch regression suite**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Debug \
  -derivedDataPath /tmp/mavio-launch-600ms-green \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/LaunchPresentationGateTests \
  -only-testing:MavioTests/LaunchScreenViewTests \
  -only-testing:MavioTests/LaunchScreenConfigurationTests \
  -only-testing:MavioTests/MavioUITests
```

Expected: all selected tests PASS. The injected probes make timing tests deterministic and add no 600 ms wall-clock wait to the test suite.

- [ ] **Step 5: REFACTOR, verify the diff, and commit**

Keep the two dependency aliases and initializer on the gate; do not introduce a separate clock abstraction or production configuration object. Run:

```bash
git diff --check
git diff -- Mavio/App/LaunchPresentationGate.swift MavioTests/LaunchPresentationGateTests.swift
git status --short
```

Then commit only the gate and its tests:

```bash
git add Mavio/App/LaunchPresentationGate.swift MavioTests/LaunchPresentationGateTests.swift
git commit -m "fix(ios): keep launch screen visible briefly"
```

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
```

Then inspect the built app's effective Info.plist and compiled storyboard, re-check PNG dimensions and hashes against the approved non-committed responses, and confirm the repository contains no Lanhu URL or duplicate background.

Cold-boot and capture:

- `Mavio Task5 Review 13 mini` (375×812 logical screen);
- `iPhone 17 Pro Max` or another larger full-screen simulator;
- landscape on an allowed simulator orientation.

Compare native launch and first SwiftUI frame for background crop, 154×112 logo size, center `(width/2, height/2-40)`, and absence of flashes or transitions. If Leo's iPhone appears in `xcrun xctrace list devices`, build/sign/install and cold-launch there for human visual acceptance.

For the approved timing change, also reinstall the signed Debug app on Leo's iPhone, terminate the existing `com.mavio.green` process, cold-launch it, and have the user confirm that the logo is perceptible without making startup feel sluggish.
