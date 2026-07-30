# iOS Interactive Swipe-Back Design

## Goal

Restore a standard iOS interactive back gesture for the app's SwiftUI navigation stacks. A swipe must track the finger, and lifting the finger must either complete one pop or return to the current page according to the system's native distance-and-velocity decision.

## Problem

`Mavio/App/InteractiveSwipeBack.swift` currently replaces the navigation controller's interactive-pop gesture delegate with an object that only decides whether the gesture may begin. The implementation does not preserve an explicit contract for interactive progress, cancellation, completion, or delegate restoration. The behavior introduced with that bridge can therefore begin a pop without delivering the expected interactive transition.

The existing verification only checks installation intent and stack depth. It does not exercise the reported behaviors: following the finger, canceling a short or reversed gesture, and completing a committed gesture exactly once.

## Scope

Apply the corrected behavior to the existing Authentication, Home, and Profile `NavigationStack` roots.

Keep:

- the existing custom back buttons;
- hidden navigation bars;
- the existing `NavigationStack(path:)` and route models;
- feature-specific navigation blockers and confirmation behavior.

Do not add a third-party navigation dependency or replace the app's navigation architecture.

## Interaction Contract

- A back gesture can begin only at the leading screen edge.
- A vertical drag or a horizontal drag that begins away from the leading edge does not navigate back.
- While the finger moves, the current page and previous page follow the system interactive-pop transition continuously.
- On lift, UIKit uses its native distance-and-velocity behavior:
  - an uncommitted or reversed gesture cancels and settles on the current page;
  - a committed gesture completes and pops exactly one page.
- A gesture cannot begin at root depth, during another navigation transition, or while an existing feature-specific blocker disallows leaving.
- Canceling a gesture leaves the bound SwiftUI navigation path unchanged.
- Completing a gesture updates the bound path once; it must not produce a second `dismiss()` or explicit path mutation.

## Architecture

Use `UINavigationController.interactivePopGestureRecognizer`, which is already the system-owned leading-edge recognizer and interactive transition driver.

`InteractiveSwipeBack` remains a stack-root SwiftUI modifier and UIKit adapter with a small interface:

```swift
extension View {
    func interactiveSwipeBack() -> some View
}
```

The adapter locates the enclosing `UINavigationController`, restores the native recognizer without initiating a pop itself, and applies only safe begin-time guards. UIKit owns gesture progress, finish/cancel selection, animation, and the final navigation-controller mutation. SwiftUI observes the completed navigation change and reconciles its bound `NavigationPath`.

The adapter must not install a competing `DragGesture`, call `dismiss()`, mutate a path, or create a custom `UIPercentDrivenInteractiveTransition`.

Installation is idempotent. If SwiftUI recreates or removes the adapter, it must not leave a stale delegate or recognizer state attached to a shared navigation controller.

## Failure and Concurrency Handling

- If no enclosing navigation controller or interactive-pop recognizer is available, installation is a safe no-op.
- Root depth is rejected before UIKit begins a transition.
- An active transition rejects a second gesture, preventing overlapping pops.
- Repeated SwiftUI updates do not add targets or recognizers.
- Adapter teardown restores only state owned by that adapter and does not overwrite a newer owner.

## Verification

Add regression coverage before changing production code.

Automated integration coverage must verify:

- a short leading-edge drag settles on the current page;
- a committed leading-edge drag returns exactly one page;
- a leading-edge drag at root depth does nothing;
- vertical and non-edge horizontal drags do not pop;
- repeated installation is idempotent;
- a gesture cannot begin during an active transition;
- Authentication, Home, and Profile stack roots retain the shared modifier.

Run the focused interaction tests, then the complete `MavioTests` suite and a simulator build.

Because XCTest does not provide a reliable public assertion while a synthetic finger remains down, perform one simulator acceptance check that pauses mid-swipe and visually confirms that both pages track the finger. Then verify short/reversed release returns to the current page and a committed release returns exactly one level.

## Rejected Approaches

### Custom percent-driven UIKit transition

This offers custom thresholds but would require taking ownership of animation and `NavigationPath` synchronization. The product explicitly chose native system judgment, so the added state and failure modes provide no benefit.

### Pure SwiftUI drag transition

This would duplicate the navigation controller's page rendering, edge recognition, velocity handling, safe-area behavior, accessibility expectations, and gesture arbitration. It is larger and less native than restoring the existing UIKit behavior.

## Acceptance Criteria

- The gesture begins only from the left edge.
- The transition follows the finger without immediately popping.
- Lifting the finger cancels or completes using native iOS behavior.
- Cancel never changes the route; completion pops exactly one route.
- Root, overlapping-transition, and existing business-blocker protections remain effective.
- No new dependency or custom navigation framework is introduced.
