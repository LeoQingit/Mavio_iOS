# Release canceled Android lazy refresh flights before dispatch

Status: completed
Type: AFK
Priority: P1

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-lazy-refresh-pre-dispatch-cancellation.md`

## Problem

`TokenRefreshCoordinator` publishes a lazy refresh flight before its first
waiter registration and performs the post-registration hook outside the
caller's cancellation cleanup region. If the caller is canceled before the
lazy task starts, the waiter and published flight can remain indefinitely
because canceling an unstarted lazy coroutine does not execute its body-level
`finally` cleanup.

A later refresh in the same scope can then join the stale flight and execute
the old flight's captured auth callback. A ghost waiter can also keep commit
authorization apparently observed after every real caller has gone away.

There is a second pre-dispatch window after `task.start()` has queued the lazy
job but before its coroutine body enters. A close can cancel and join that job
without running the body, so neither the independent `result` nor the existing
body-level `finally` completes. The refresh waiter can then remain suspended
after `closeAndDrain()` has already returned.

## Decision

Make creation of a new flight and ownership by its first waiter one publication
transaction. Cover every post-registration suspension with the existing waiter
cancellation path. Make job termination the authoritative bridge to result and
flight cleanup even when the coroutine body never enters. Cleanup remains
exactly once, outside the flight mutex, and drain APIs wait for it.

The regression seam is the supported `refresh(loader, scope)` behavior. Existing
internal scheduling hooks may make the race deterministic, but assertions must
observe cancellation, loader selection, commit behavior, and subsequent reuse
of the same scope.

## Acceptance criteria

- [x] Canceling the first caller after flight registration but before task start
  does not start its loader or retain its waiter/flight.
- [x] A later refresh in the same scope starts only its own loader and completes
  normally; no old callback or ghost waiter can authorize a commit.
- [x] Flight publication cannot leave a zero-waiter lazy flight when caller
  cancellation races first-waiter registration.
- [x] Canceling a started-but-not-entered lazy job completes its result, releases
  its flight, and cannot leave a refresh waiter suspended after drain returns.
- [x] Pre-body cancellation invokes no load, commit, or discard callback.
- [x] A concurrent surviving waiter still owns the shared flight and is not
  canceled or displaced by another waiter's cancellation.
- [x] Completion cleanup is exactly once, runs outside the flight mutex, is
  awaited by scoped/global drain, and preserves started-flight behavior.
- [x] Both independent P1 regression identities are enforced by the
  authoritative required runtime gate; focused, class, required, and full
  module checks are GREEN.

Required regression identities:

- `canceling first waiter before lazy refresh dispatch releases flight()`
- `drains finish started but not entered lazy refresh cancellation and cleanup()`

## Verification

- Deterministic RED reproduced both the first-waiter pre-dispatch leak and the
  started-but-not-entered result/lifecycle hang.
- Review RED proved a drain could return before lifecycle termination; the
  completion signal now follows lifecycle removal.
- Review RED proved lifecycle-hook failure could strand reentrant global close;
  the failure now flows through both lifecycle cleanup and `closeCompletion`.
- `TokenRefreshCoordinatorTest`: 99 tests, 0 failures.
- Unfiltered `:mavio-network:test`: 699 tests, 0 failures, 0 errors, 1 existing
  skip.
- `:mavio-network:requiredNetworkTests`: 80 tests, 0 failures.
- `:mavio-network:check`: GREEN, including JaCoCo verification and critical
  target presence.
- Independent concurrency, close/failure, test-quality, and governance reviews
  completed. Confirmed in-scope findings were resolved and re-tested.
- Android module commit: `f7f03a6`.
- Android parent gitlink commit: `837e7bf`.

## Review disposition

- Escaped `CurrentFlightContext` close reentry and scoped drain of an older
  replaced running flight remain outside the user's locked seven-item scope and
  were not changed.
- The next locked item owns scoped discard-failure consumption; it is not folded
  into this lifecycle fix.
- No public API, refresh policy, or eager-dispatch behavior changed.

## Exclusions

- No public API or refresh policy change.
- No heavier auth state machine or eager refresh dispatch.
- No changes to the other explicitly deferred runtime/privacy/input issues.
