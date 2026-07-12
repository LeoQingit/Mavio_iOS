# iOS Analysis Ring Animation Correction Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hide the Upload page's large-ring endpoint dot at 100% and make the active stage's mini ring fill clockwise, then erase clockwise, in a continuous 1.4-second cycle.

**Architecture:** Keep `TimelineView(.animation)` as the sole mini-ring animation driver. Extract deterministic internal geometry helpers for large-dot visibility and mini-ring trim bounds so boundary semantics are testable without introducing mutable animation state.

**Tech Stack:** SwiftUI, XCTest, Xcode, `xcrun devicectl`.

---

### Task 1: Lock Ring Boundary Semantics With Failing Tests

**Files:**
- Modify: `MavioTests/MavioUITests.swift`
- Test: `MavioTests/MavioUITests.swift`

- [x] **Step 1: Add fail-first large-ring visibility assertions**

Add this test to `MavioUITests`:

```swift
func testAnalysisProgressRingEndpointDotVisibility() {
    XCTAssertFalse(AnalysisProgressRing.shouldShowProgressDot(for: 0))
    XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0.5))
    XCTAssertTrue(AnalysisProgressRing.shouldShowProgressDot(for: 0.999))
    XCTAssertFalse(AnalysisProgressRing.shouldShowProgressDot(for: 1))
    XCTAssertFalse(AnalysisProgressRing.shouldShowProgressDot(for: 2))
}
```

- [x] **Step 2: Add fail-first mini-ring phase assertions**

Add this test to `MavioUITests`:

```swift
func testMiniAnalysisSpinnerTrimBoundsFillThenEraseClockwise() {
    assertMiniSpinnerBounds(phase: 0, from: 0, to: 0)
    assertMiniSpinnerBounds(phase: 0.25, from: 0, to: 0.5)
    assertMiniSpinnerBounds(phase: 0.5, from: 0, to: 1)
    assertMiniSpinnerBounds(phase: 0.75, from: 0.5, to: 1)
    assertMiniSpinnerBounds(phase: 1, from: 1, to: 1)
}

private func assertMiniSpinnerBounds(
    phase: Double,
    from expectedFrom: CGFloat,
    to expectedTo: CGFloat,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    let bounds = MiniAnalysisSpinner.trimBounds(for: phase)
    XCTAssertEqual(bounds.from, expectedFrom, accuracy: 0.0001, file: file, line: line)
    XCTAssertEqual(bounds.to, expectedTo, accuracy: 0.0001, file: file, line: line)
}
```

- [x] **Step 3: Run focused tests and verify RED**

Run:

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=D814271A-92D3-4097-B070-5ADC2EC25D92' \
  -derivedDataPath /tmp/MavioRingAnimationTDD \
  test \
  -only-testing:MavioTests/MavioUITests/testAnalysisProgressRingEndpointDotVisibility \
  -only-testing:MavioTests/MavioUITests/testMiniAnalysisSpinnerTrimBoundsFillThenEraseClockwise
```

Expected: compilation fails because `AnalysisProgressRing.shouldShowProgressDot(for:)` and `MiniAnalysisSpinner.trimBounds(for:)` do not exist and `MiniAnalysisSpinner` is private.

- [x] **Step 4: Commit the failing tests**

```bash
git add MavioTests/MavioUITests.swift
git commit -m "test(ios): specify analysis ring animation bounds"
```

### Task 2: Implement Large-Dot and Mini-Ring Behavior

**Files:**
- Modify: `Mavio/Features/Analysis/AnalysisProgressRing.swift`
- Modify: `Mavio/Features/Analysis/AnalysisStageList.swift`
- Test: `MavioTests/MavioUITests.swift`

- [x] **Step 1: Add the large-ring visibility helper**

Add to `AnalysisProgressRing`:

```swift
static func shouldShowProgressDot(for fraction: Double) -> Bool {
    let clampedFraction = min(max(fraction, 0), 1)
    return clampedFraction > 0 && clampedFraction < 1
}
```

Replace the current endpoint condition with:

```swift
if Self.shouldShowProgressDot(for: clampedFraction) {
    Circle()
        .fill(.white)
        .frame(width: Self.progressDotSize, height: Self.progressDotSize)
        .offset(progressDotOffset(radius: centerlineRadius))
}
```

- [x] **Step 2: Add deterministic mini-ring trim bounds**

Make `MiniAnalysisSpinner` internal and add:

```swift
struct MiniAnalysisSpinner: View {
    static let cycleDuration: TimeInterval = 1.4

    struct TrimBounds {
        let from: CGFloat
        let to: CGFloat
    }

    static func trimBounds(for cyclePhase: Double) -> TrimBounds {
        let phase = min(max(cyclePhase, 0), 1)
        if phase <= 0.5 {
            return TrimBounds(from: 0, to: CGFloat(phase * 2))
        }
        return TrimBounds(from: CGFloat((phase - 0.5) * 2), to: 1)
    }
```

- [x] **Step 3: Render the mini ring from both trim edges**

Inside `TimelineView(.animation)`, replace the ping-pong fraction with:

```swift
let cyclePhase = timeline.date.timeIntervalSinceReferenceDate
    .truncatingRemainder(dividingBy: Self.cycleDuration) / Self.cycleDuration
let trim = Self.trimBounds(for: cyclePhase)
```

Replace the progress-circle trim with:

```swift
.trim(from: trim.from, to: trim.to)
```

Keep the existing 18pt frame, 2pt round stroke, AngularGradient, and 90-degree rotation unchanged.

- [x] **Step 4: Run focused tests and verify GREEN**

Run the Task 1 command again.

Expected: both tests pass.

- [x] **Step 5: Run the full UI contract suite**

Run:

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=D814271A-92D3-4097-B070-5ADC2EC25D92' \
  -derivedDataPath /tmp/MavioRingAnimationTDD \
  test \
  -only-testing:MavioTests/MavioUITests
```

Expected: `MavioUITests` passes with zero failures.

- [x] **Step 6: Commit the implementation**

```bash
git add \
  Mavio/Features/Analysis/AnalysisProgressRing.swift \
  Mavio/Features/Analysis/AnalysisStageList.swift
git commit -m "fix(ios): correct analysis ring animation"
```

### Task 3: Contract and Device Verification

**Files:**
- Modify: `docs/superpowers/plans/2026-07-12-ios-analysis-ring-animation-correction.md`

- [x] **Step 1: Verify the simulator behavior**

Run the Debug app on simulator `D814271A-92D3-4097-B070-5ADC2EC25D92` with an active analysis fixture. Confirm:

```text
Large ring at 100%: no white endpoint dot.
Mini ring first 0.7s: six-o'clock leading edge fills clockwise to a closed ring.
Mini ring next 0.7s: six-o'clock trailing edge erases clockwise to an empty ring.
Cycle repeats without a counterclockwise reversal.
```

Execution note: the user explicitly stopped further recording and frame-by-frame
verification on 2026-07-12. The retained acceptance evidence is the deterministic
trim-bound XCTest coverage and the 100% simulator check; the temporary active
analysis fixture was restored before completion.

- [x] **Step 2: Run a Release simulator build**

```bash
xcodebuild \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -configuration Release \
  -destination 'platform=iOS Simulator,id=D814271A-92D3-4097-B070-5ADC2EC25D92' \
  -derivedDataPath /tmp/MavioRingAnimationRelease \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Expected: `BUILD SUCCEEDED`.

- [x] **Step 3: Build and install the Debug app on the connected iPhone**

Use Xcode's selected Team `869BNUC264` and run destination `Leo's iPhone`. Install the resulting `Mavio.app`, then launch it with:

```bash
xcrun devicectl device process launch \
  --device C3CDA859-E415-5B40-990D-FBA95F0747B1 \
  --terminate-existing \
  --environment-variables '{"MAVIO_DEBUG_SHOW_MAIN":"1","MAVIO_DEBUG_USER_ID":"codex-device-test"}' \
  ai.volosophy
```

Expected: launch succeeds and the temporary Debug user reaches the main UI.

Final verification launched `ai.volosophy` with `codex-device-test`; iPhone
Mirroring showed the Home tab directly, behind the system local-network
permission prompt. The final `MavioUITests` run passed 27 tests with zero
failures.

- [x] **Step 4: Complete the plan checklist and commit documentation**

Mark completed checklist items in this plan, then run:

```bash
git add docs/superpowers/plans/2026-07-12-ios-analysis-ring-animation-correction.md
git commit -m "docs(ios): complete ring animation correction plan"
```

Preserve the user's existing uncommitted `Mavio.xcodeproj/project.pbxproj`, `Mavio/Info-Debug.plist`, and `tmp/` changes.
