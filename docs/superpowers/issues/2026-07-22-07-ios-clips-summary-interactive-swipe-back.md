# Restore interactive swipe-back from Clips and Summary

Status: complete

Depends on: `docs/superpowers/issues/2026-07-22-05-ios-native-interactive-swipe-back-adapter.md`

Spec: `docs/superpowers/specs/2026-07-22-ios-interactive-swipe-back-design.md`

## Goal

Make the Clips and Summary sections honor the same native leading-edge interactive
pop contract as authentication, while preserving the existing confirmation behavior
when clip work prevents an immediate departure.

## Phases

1. Add an XCUITest fixture that hosts the real `ClipsView` in its production-style
   `NavigationStack`; prove a short edge drag incorrectly leaves Summary before the
   fix and a committed drag should return exactly one level.
2. Make the smallest production change that restores UIKit's
   `interactivePopGestureRecognizer` whenever Clips can leave immediately, without
   bypassing active-task or blocking-overlay safeguards.
3. Run focused interaction, adapter, and Clips confirmation tests, then review the
   scoped diff for spec compliance and lifecycle safety.

## Acceptance criteria

- A short leading-edge drag on Summary stays on Summary.
- A committed leading-edge drag from Clips or Summary follows UIKit and returns one
  navigation level.
- Blocking overlays cannot begin an interactive pop.
- Active, pending, or failed clip work still requires the existing stop-and-leave
  confirmation path.
- No additional navigation transition or production path mutation is introduced.
- Existing unrelated worktree changes remain untouched.

## Verification results

- The real-Clips Summary short-drag UI test failed before the production change:
  `Session summary` disappeared after a 20% leading-edge drag.
- The same test passed after the gate stopped replacing UIKit's gesture in the idle
  state.
- The complete interaction suite passed: 8 passed, 0 failed.
- `InteractiveSwipeBackAdapterTests` passed: 8 passed, 0 failed, including hosted
  confirmation/blocked/interactive mode changes and teardown restoration.
- `ClipStopConfirmationTests` passed: 17 passed, 0 failed, including a red/green
  regression that tracks empty → active → stopped task-work state and initial
  failed/pending work.
- The complete `MavioTests` suite passed after lifecycle hardening with 1,332 passed,
  5 skipped real-backend tests, and 0 failures.
- Final spec and standards reviews approved the change with no P0-P3 findings.

## Root cause

`NavigationPopGestureGate` disabled the native interactive-pop recognizer for every
Clips state and installed a second screen-edge recognizer that called `attemptLeave()`
as soon as the gesture began. Summary is a section inside `ClipsView`, so it inherited
the same immediate departure behavior. The gate now uses UIKit's recognizer whenever
the model can leave immediately and retains the confirmation recognizer only while
clip work requires stop-and-leave confirmation. Its three modes are mutually
exclusive, and teardown/controller migration restores the prior native-recognizer
state only while the gate still owns its last applied value.
