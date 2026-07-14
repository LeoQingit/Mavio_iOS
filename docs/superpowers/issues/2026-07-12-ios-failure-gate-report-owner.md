# Bind the iOS failure gate to its report winner

Status: complete

## What to build

Atomically assign report ownership and its request epoch lease so losing waiters cannot replace the lease later consumed by the unique cleanup callback.

## Acceptance criteria

- [x] The report winner's lease remains authoritative while cleanup is suspended.
- [x] Report losers cannot mutate the winner's session binding or lease.
- [x] Concurrent same-flight failure performs one successful cleanup consume.
- [x] Stale epoch and generation bindings remain rejected.

## Implementation

- `TokenRefreshFailureReportGate` now claims report ownership and binds the winner's request epoch lease in one lock-protected operation.
- A waiter that loses report ownership cannot mutate the claimed gate through later request-epoch pre-binding.
- Cancelled tasks are rejected at both failure-gate request-lease write entries before they can bind a lease or consume report ownership.
- Existing no-lease/custom-auth handling and `markReportedIfNeeded()` remain source compatible.

## TDD evidence

- RED: two public `refreshTokenIfNeeded()` waiters sharing one failed flight produced one cleanup callback but `consumeSessionBindingIfMatches` returned `false` after the loser replaced the winner lease and finished.
- GREEN: the same deterministic interleaving returns one cleanup callback and one successful consume; the public `send()` proactive-refresh path has the same regression coverage.
- Stale epoch claim rejection leaves report ownership available, and stale generation consumption remains rejected.
- Full `swift test`: 607 tests, 0 failures.

## Blocked by

- `2026-07-12-ios-cancel-before-refresh-cleanup.md` (complete)
