# iOS Analysis Ring Completion Hold Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Align the Upload analysis ring endpoint and gradient with the confirmed design, then hold the completed Upload page at 100% for 600ms before entering Clips.

**Architecture:** Keep the existing 210pt SwiftUI ring and real coordinator progress. Expose only the fixed geometry/color-stop constants required for contract tests, and delay consumption-driven navigation in `MainTabView` while guarding that the same Upload route is still visible.

**Tech Stack:** SwiftUI, Observation, Swift concurrency, XCTest, Xcode.

## Global Constraints

- Ring size remains 210pt and both ring strokes remain 12pt.
- The progress path starts at 6 o'clock and advances clockwise.
- The gradient is `rgba(216, 255, 61, 1)` at 6 o'clock, `rgba(30, 255, 0, 1)` at 12 o'clock, and returns to `rgba(216, 255, 61, 1)` at the closed 6 o'clock endpoint.
- The progress stroke's 12pt round cap has a 6pt radius. The white endpoint dot is concentric with that cap and has a 5pt radius and 10 x 10pt frame. The existing SwiftUI `Circle().stroke` path centerline is the laid-out circle path itself, so for every actual diameter `D`, the dot-center orbit uses radius `D / 2`; 105pt is the 210pt baseline.
- The white endpoint dot remains visible at 100% and is placed at 6 o'clock.
- A completed non-empty analysis remains visibly at 100% for exactly 600ms before entering Clips.
- A completed zero-clip analysis remains on Upload and never starts delayed navigation.
- Delayed navigation must not fire after the user has left the matching Upload route.
- Preserve the user's current Team, bundle identifier, and Info-Debug.plist changes without staging them.

---

### Task 1: Ring Geometry and Gradient Contract

**Files:**
- Modify: `Mavio/Features/Analysis/AnalysisProgressRing.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: real `fraction` and `isComplete` values.
- Produces: `AnalysisProgressRing.progressDotOrbitRadius` and the confirmed rendered ring.

- [x] Add a failing contract test asserting the 210pt size, 12pt line width, 10pt dot, 105pt baseline orbit, responsive `D / 2` centerline geometry, and `[0, 0.5, 1]` gradient stop locations.
- [x] Run `MavioUITests` and confirm the missing constants fail compilation.
- [x] Implement the constants, three explicit AngularGradient stops over 0...360 degrees, 6 o'clock rotation, and endpoint-dot visibility through 100%.
- [x] Run the focused test and confirm it passes.

### Task 2: 600ms Completion Hold

**Files:**
- Modify: `Mavio/App/MainTabView.swift`
- Modify: `MavioTests/MavioUITests.swift`

**Interfaces:**
- Consumes: `AnalysisSessionCoordinator.completedSessionID` and `HomeAnalysisFlow.path`.
- Produces: `MainTabView.Metrics.analysisCompletionHold` and guarded delayed Clips navigation.

- [x] Add a failing contract test asserting an exact 600ms hold.
- [x] Consume the one-shot completion event immediately, sleep for 600ms, and navigate only when `flow.path == [.analysis(sessionID)]` after the hold.
- [x] Keep the existing coordinator rule that publishes no completion event for zero clips.
- [x] Run focused tests and simulator visual verification.
- [x] Complete independent review and commit only implementation, tests, and documentation.
- [ ] Re-run the signed device build from an Xcode/Terminal process with keychain signing access; the Codex shell reaches `codesign` but cannot unlock the user's signing key.
