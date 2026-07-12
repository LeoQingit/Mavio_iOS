# Clips Embedded List and Scrubber Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make clip rows an independent vertical list in every Clips mode and keep the playback thumb draggable across repeated gestures.

**Architecture:** Keep the navigation and Clips summary/player/header in a fixed upper `VStack`, then give the clip rows the remaining height in their own vertical `ScrollView`. Keep the existing UIKit scrub recognizer, but place it inside the same translated view subtree as the visible thumb so hit testing follows current progress.

**Tech Stack:** SwiftUI, UIKit gesture recognizers, XCTest, Xcode build/test tooling.

## Global Constraints

- Apply the embedded clip-row list in both normal and multi-select modes.
- A vertical gesture beginning inside the row list scrolls only that list; the upper Clips content does not scroll.
- Preserve all confirmed row geometry, spacing, selection, playback, and transition behavior.
- Preserve the current 22 x 22pt playback-thumb hit area and fixed playback-track width.
- Do not modify networking or deferred visual assets.
- Do not add dependencies.

---

### Task 1: Independent Clip Rows Scroll Region

**Files:**
- Modify: `Mavio/Features/Clips/ClipsView.swift`
- Modify: `docs/superpowers/specs/2026-07-10-ios-clips-ui-confirmation.md`

**Interfaces:**
- Consumes: `clipRows(_:) -> some View`, `AllClipsToolbar`, the existing `ClipsFeatureModel` state.
- Produces: one fixed upper Clips layout followed by one independent vertical row `ScrollView` in every mode.

- [x] **Step 1: Record the superseding scroll contract in the confirmation spec**

Replace the single-page-scroll requirements with an explicit fixed upper region and independently scrolling row list for normal and multi-select modes.

- [x] **Step 2: Restructure `page(_:geometry:)`**

Keep `summary`, distribution, legend, player, and `AllClipsToolbar` in the outer `VStack`. Wrap only `clipRows(model)` in `ScrollView(showsIndicators: false)`, retain 24pt horizontal margins, 8pt top spacing, and bottom safe-area padding, and keep the existing speed-menu dismissal drag on that list.

- [x] **Step 3: Build the app**

Run:
```bash
xcodebuild -quiet -project Mavio.xcodeproj -scheme Mavio -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/MavioClipsDerived build
```
Expected: exit code 0.

### Task 2: Repeated Playback Thumb Dragging

**Files:**
- Modify: `Mavio/Features/Clips/ClipsPlayerViews.swift`
- Test: `MavioTests/ClipsFormattingTests.swift`

**Interfaces:**
- Consumes: `ClipScrubGestureTarget`, `ClipScrubInteraction`, `ClipPlaybackController` scrubbing callbacks.
- Produces: a recognizer hit area that always shares the visible thumb's current translated position.

- [x] **Step 1: Add a repeated interaction regression test**

Extend the existing `ClipScrubInteraction` test to begin, update, finish, then begin and finish a second drag from the first drag's resulting progress. Verify both gestures produce independent fractions.

- [x] **Step 2: Run the focused test and inspect the failure boundary**

Run:
```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -only-testing:MavioTests/ClipsFormattingTests test
```
Expected: the interaction state test passes, confirming the state machine resets; visual hit testing remains the failing layer identified by simulator reproduction.

- [x] **Step 3: Move the hit target with the thumb**

Apply `ClipScrubGestureTarget` before the thumb's progress `offset`, so both the visible circles and UIKit recognizer receive one shared translation. Do not change scrub math, callbacks, or hit-area size.

- [x] **Step 4: Run focused tests and simulator interaction verification**

Run the focused test command again, launch the Clips fixture, drag the thumb twice from its new location, and confirm both gestures update playback progress.

- [x] **Step 5: Run the Release build and commit**

Run the Release build command from Task 1, inspect `git diff`, exclude `tmp/`, and commit the implementation and documentation.
