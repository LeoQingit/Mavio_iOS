# Release canceled Android lazy refresh flights before dispatch

Status: in-progress
Type: AFK
Priority: P2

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

## Decision

Make creation of a new flight and ownership by its first waiter one publication
transaction. Cover every post-registration suspension with the existing waiter
cancellation path. When the last waiter cancels before the lazy task enters its
operation, complete the flight lifecycle explicitly and exactly once outside
the flight mutex; normal started flights retain their existing completion path.

The regression seam is the supported `refresh(loader, scope)` behavior. Existing
internal scheduling hooks may make the race deterministic, but assertions must
observe cancellation, loader selection, commit behavior, and subsequent reuse
of the same scope.

## Acceptance criteria

- [ ] Canceling the first caller after flight registration but before task start
  does not start its loader or retain its waiter/flight.
- [ ] A later refresh in the same scope starts only its own loader and completes
  normally; no old callback or ghost waiter can authorize a commit.
- [ ] Flight publication cannot leave a zero-waiter lazy flight when caller
  cancellation races first-waiter registration.
- [ ] A concurrent surviving waiter still owns the shared flight and is not
  canceled or displaced by another waiter's cancellation.
- [ ] Completion cleanup is exactly once, runs outside the flight mutex, and
  preserves scoped/global close and started-flight behavior.
- [ ] The exact regression identity is enforced by the authoritative required
  runtime gate; focused, class, required, and full module checks are GREEN.

## Exclusions

- No public API or refresh policy change.
- No heavier auth state machine or eager refresh dispatch.
- No changes to the other explicitly deferred runtime/privacy/input issues.

