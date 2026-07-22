# Verify interactive swipe-back across app navigation stacks

Status: ready-for-human

Depends on: `docs/superpowers/issues/2026-07-22-05-ios-native-interactive-swipe-back-adapter.md`

Spec: `docs/superpowers/specs/2026-07-22-ios-interactive-swipe-back-design.md`

## Goal

Verify the corrected native gesture across Authentication, Home, and Profile and review the completed change against the approved specification.

## Scope

- Confirm the shared modifier remains installed at all three navigation-stack roots.
- Run the focused interaction tests, complete `MavioTests`, and a simulator build.
- Perform simulator acceptance for mid-gesture tracking, cancel/reverse, committed completion, root behavior, and repeated fast attempts.
- Review the complete diff first for spec compliance, then for code quality, lifecycle safety, and over-engineering.

## Verification

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioInteractionUITests/InteractiveSwipeBackTests

xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO -only-testing:MavioTests

xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO
```

## Acceptance criteria

- Authentication, Home, and Profile satisfy the same leading-edge contract.
- Mid-swipe pages visibly track the finger.
- Short/reversed release stays; committed release returns exactly one level.
- Root, vertical, non-edge, overlapping, and repeated attempts do not corrupt navigation state.
- Spec review and code-quality review have no unresolved blocking findings.
- Unrelated worktree changes remain untouched.

## Verification results

Automated verification was run on iPhone 17 Pro / iOS 26.5 Simulator.

- Static inspection confirms that the Authentication root in `ContentView`, and the
  Home and Profile roots in `MainTabView`, each retain exactly one
  `.interactiveSwipeBack()` modifier on their `NavigationStack` root content.
- The five focused interaction tests passed: short leading-edge cancellation,
  committed one-level pop, root rejection, vertical rejection, and non-edge
  rejection.
- The six hosted adapter tests passed, covering two independently hosted navigation
  controllers, idempotent rendering, delegate restoration (including out-of-order
  teardown), root/active-transition begin guards, and strict window fallback.
- A repeated-attempt UI regression was added and passed. Three consecutive committed
  edge drags from depth three produced exactly two pops and stopped safely at root.
- The complete `MavioTests` rerun passed with 1,329 passed, 5 skipped real-backend
  tests, and 0 failures. The first run had one unrelated transient failure at
  `ClipDeleteConfirmationTests.swift:132`; that test passed both in isolation and in
  the complete rerun.
- The simulator build completed successfully with code signing disabled.

Commands:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioInteractionUITests/InteractiveSwipeBackTests

xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MavioTests/InteractiveSwipeBackAdapterTests

xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO -only-testing:MavioTests

xcodebuild build -quiet -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO
```

## Hygiene check

The completed swipe-back change contains no debug logging, temporary gesture probes,
additional gesture recognizers or targets, SwiftUI `DragGesture`, `dismiss()` call,
custom percent-driven transition, or production navigation-path mutation. The only
explicit path assignment is the DEBUG-only test fixture's initial route seeding.
Existing unrelated network work and the user's `project.pbxproj` development-team
changes were not modified during this ticket.

## Human acceptance remaining

XCTest's public coordinate gesture API returns after release and application idle;
it does not expose a reliable assertion while the synthetic finger remains down or a
multi-segment reverse path. It also serializes gesture calls, so sequential automation
does not prove behavior under genuinely rapid or overlapping input. These checks are
intentionally not reported as automated passes:

1. Pause a left-edge swipe around 30–50% and visually confirm that the current and
   previous pages track the finger continuously.
2. Move the same swipe back toward the left edge before release and confirm it settles
   on the current page without changing the route.
3. Release a committed swipe and confirm it returns exactly one level, then repeat at
   the root and confirm it remains at the root.
4. Perform rapid repeated edge swipes, including starting another attempt while the
   first transition is settling, and confirm there is no duplicate pop or corrupted
   navigation state.

After those four simulator checks pass, this ticket can move from `ready-for-human` to
`complete`.
