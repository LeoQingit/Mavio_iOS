# Restore native interactive swipe-back adapter

Status: ready-for-agent

Depends on: `docs/superpowers/issues/2026-07-22-04-ios-interactive-swipe-back-red-harness.md`

Spec: `docs/superpowers/specs/2026-07-22-ios-interactive-swipe-back-design.md`

## Goal

Make a leading-edge swipe use UIKit's native interactive transition so it follows the finger and uses system finish/cancel judgment.

## Scope

- Modify `Mavio/App/InteractiveSwipeBack.swift` only as required by the RED interaction slices.
- Keep the existing `interactiveSwipeBack()` interface and all three call sites.
- Reuse the existing `UINavigationController.interactivePopGestureRecognizer`; do not add recognizers or targets.
- Preserve UIKit's target/action transition driver and the recognizer's existing enabled state.
- Permit begin only above root depth and when another navigation transition is not active.
- Make installation idempotent and restore adapter-owned delegate state safely during teardown or controller replacement.
- Do not add a SwiftUI `DragGesture`, call `dismiss()`, mutate a navigation path, or create `UIPercentDrivenInteractiveTransition`.

## TDD slices

1. Make the short leading-edge cancellation test GREEN with the minimum adapter correction.
2. Make the committed gesture test GREEN and prove exactly one pop.
3. Make root, vertical, and non-edge gesture tests GREEN.
4. Add the smallest hosted ownership/lifecycle regression needed to cover repeated installation and teardown without coupling tests to private UIKit types.

## Verification

Run the focused UI command from Ticket 04 after every slice, followed by the focused hosted regression tests.

## Acceptance criteria

- Partial or reversed gestures settle on the current route.
- Committed gestures pop exactly one route.
- Root and overlapping transitions reject the gesture.
- Repeated SwiftUI updates add no recognizers or targets.
- Teardown does not leave a stale adapter delegate or overwrite a newer owner.
- No new dependency or navigation architecture is introduced.

