# Restore native interactive swipe-back adapter

Status: complete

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

## Diagnosis and implementation

The ranked lifecycle/timing hypothesis was correct. The committed RED fixture showed
that `UIViewControllerRepresentable.updateUIViewController` ran while both `parent`
and `navigationController` were `nil`. Because the installer lived on the root page
which the fixture immediately pushed behind two destinations, neither
`viewDidAppear` nor `didMove(toParent:)` supplied a later installation opportunity.
Removing `isHidden`, moving installation to `didMove(toParent:)`, and deferring the
same controller lookup by one main-queue turn each remained RED.

The adapter now uses a transparent, non-interactive `UIViewRepresentable`. It first
resolves its owning navigation controller through the responder chain. The initial
deep-link-style single-stack fixture has no attached root responder chain, so it uses
the controller tree only when the application has exactly one `UIWindowScene`, that
scene has exactly one foreground-active key window, and that window contains exactly
one navigation controller. Multiple scenes or navigation controllers return no
fallback. Home and Profile instead resolve their respective owners through the
attached view's responder chain.

The adapter continues to reuse UIKit's existing interactive-pop recognizer without
adding targets, recognizers, or changing `isEnabled`. It guards root depth and an
active transition, installs idempotently, restores the previous delegate on teardown
or controller replacement, and does not overwrite a newer adapter owner. No delegate
forwarding was added because the lifecycle correction made the interaction suite
GREEN, so the lower-ranked controller-replacement and forwarding hypotheses were not
needed.

## Verification results

The focused UI suite passed all five committed interactions on iPhone 17 Pro / iOS
26.5 Simulator: short leading-edge cancellation, one committed pop, root rejection,
vertical rejection, and non-edge rejection.

The hosted adapter regression uses two real `UINavigationController` instances and
two real SwiftUI modifier instances in one window. It verifies that each modifier
becomes the delegate of its own recognizer, repeated rendering preserves each owner,
and dismantling one restores only its prior delegate without changing the other.

An attempted hosted active-transition test was discarded because
`pushViewController(animated: true)` completed synchronously in the XCTest host and
never exposed a non-`nil` transition coordinator. It produced the same failure with
and without the production guard and therefore was not a valid regression seam. A
small begin-decision seam now receives the real stack depth and transition-coordinator
state from the installed public gesture delegate. Its regression proves root and
active-transition rejection. A hosted `UINavigationController` subclass supplies a
test coordinator through the real `transitionCoordinator` property; the real
modifier-installed delegate permits depth greater than one without the coordinator
and rejects it when the coordinator is present. Hard-coding the production wiring to
`false` made this integration test RED before the real coordinator wiring was restored.

## Review remediation

The post-implementation review identified two lifecycle edge cases and one coverage
gap. Regression-first remediation added:

- a real hosted `original -> A -> B -> C` delegate-owner chain dismantled in `A`, `B`,
  `C` order; recursive owner splicing now restores `original` after out-of-order
  teardown;
- pure selection coverage requiring all candidates to come from one scene and that
  scene to have exactly one foreground-active key window; a second inactive scene
  makes fallback ineligible even when another scene owns the sole active key window.
  The installer observes scene activation so the initial detached-root fixture
  retries after the strict selector becomes eligible;
- red-capable begin-decision coverage, verified RED while transition state was
  deliberately ignored and GREEN after restoring the transition guard, plus a real
  installed-delegate integration that injects a test coordinator through an
  overridden UIKit `transitionCoordinator` property.

Commands:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioInteractionUITests/InteractiveSwipeBackTests

xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:MavioTests/InteractiveSwipeBackAdapterTests
```
