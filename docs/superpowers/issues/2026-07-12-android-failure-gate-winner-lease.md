# Android Failure-Gate Winner Lease Can Be Replaced

Status: complete

## Problem

Concurrent requests sharing one failed refresh flight also share one
`TokenRefreshFailureReportGate`. Report ownership and request-epoch lease binding
are separate operations, and the gate stores only one replaceable lease.

A report loser can therefore replace the winner's lease while the winner's
terminal invalidation is suspended. If the loser finishes first, the winner later
observes an inactive foreign lease, skips cleanup, and cannot retry because report
ownership has already been consumed.

## Production impact

- The terminally invalid token/session can remain installed.
- `loginRequired` can remain false.
- Later protected requests can continue failing against the stale session.
- The interleaving requires concurrent same-flight waiters and terminal refresh
  failure, so the confirmed severity is P2 rather than P1.

## Required behavior

- Claim report ownership and bind the winning request lease atomically.
- Once report ownership is claimed, losing waiters cannot replace the winner's lease.
- Preserve current stale epoch/generation rejection.
- Match the existing iOS winner-lease semantics without changing public API.

## TDD target

Create two public-path waiters sharing one failed refresh flight. Pause the report
winner during cleanup, let the loser attempt to bind and finish its lease, then
verify the winner still consumes its own active lease exactly once and enters the
existing login-required cleanup path.

## Evidence

- Independently confirmed by two runtime/auth review agents.
- Android gate lease mutation: `TokenRefreshCoordinator.kt` around lines 1027-1037.
- Report claim: `AuthSession.kt` around line 280.
- Cleanup consumption: `AppAuthSessionCoordinator.kt` around line 721.
- iOS already has the desired atomic winner binding and deterministic concurrent
  regression coverage.

## Implementation

- Report ownership and the winning request lease are claimed under the gate's
  existing session-generation lock.
- Protected `send()` and public `refreshTokenIfNeeded()` cleanup paths use the
  lease-aware atomic claim helper.
- Pre-binding becomes immutable after report claim, so losing waiters cannot
  replace the winner lease.
- Claimed cleanup consumes by epoch/generation even if the winner lease has
  since finished; unclaimed consumption retains the active-lease requirement.
- Stale leases are checked before and inside the claim lock and cannot consume
  report ownership.

## TDD evidence

- RED: the old bind-then-mark implementation let a losing waiter replace the
  winner lease; finishing the loser made winner consumption return `false`.
- RED: claimed cleanup returned `false` after the winner lease finished.
- GREEN: gate-level, context-handler, protected `send()`, and public
  `refreshTokenIfNeeded()` two-waiter regressions all preserve one successful
  winner consume.
- Independent concurrency and call-chain reviews found no remaining P1/P2.
