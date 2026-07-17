# Android Observed Fatal Single-Delivery Design

## Context

`TokenRefreshFlight` retains completed flights until lifecycle cleanup removes
them. A waiter may observe `result` before that removal. If `closeAndDrain()`
snapshots the flight during this interval, `rethrowDrainResultFailure()` currently
throws `taskFailure` again even though `didObserveResult` is already true.

The defect is ownership selection, not lifecycle waiting. Close must continue to
wait for every snapshotted flight, but waiting must not make an already consumed
primary result deliverable again.

## Chosen model

Use the existing observation bit as the ownership boundary:

1. `drainFailure` is produced by explicit cleanup work and always belongs to a
   drain. It has first priority regardless of `didObserveResult`.
2. A normal drain snapshots `didObserveResult` under the flight mutex when it
   enters `cancelAndDrain()`. If the result was already observed at admission,
   the drain returns without replaying `taskFailure` or the result exception.
3. If the result was not observed when the drain entered, that drain retains
   its existing ownership of `taskFailure` or the completed result exception,
   even if a waiter observes the result while the drain waits for cleanup.
4. Reentrant skipped-flight failure selection is unchanged. Its existing
   contract intentionally permits the pending close and waiter to observe the
   current flight failure through different ownership paths.

This changes no public API and adds no persistent state. It carries one lock-held
observation snapshot from normal drain admission to the later failure selector.
That admission boundary distinguishes the defective later drain from an already
pending drain that existing contracts require to observe the flight failure.

## Alternatives rejected

### Remove observed flights immediately

Removing a flight when a waiter observes it would reduce the race window but
would couple result delivery to lifecycle ownership and could let close return
before cleanup finishes.

### Make close await lifecycle removal before selecting failures

This adds ordering and self-wait complexity without solving failure ownership as
directly. The flight is already awaited; only the result selector is wrong.

## Deterministic tests

The seam is the public `TokenRefreshCoordinator.closeAndDrain()` result.

- Strengthen the observed fatal refresh test with the existing lifecycle cleanup
  hook. Hold lifecycle removal after the waiter consumes the fatal, start close,
  then release cleanup. Close must succeed.
- Apply the same barrier to the wrapped fatal pre-commit discard test.
- Keep and run an unobserved-fatal drain control to prove the repair does not
  suppress a fatal that has no waiter owner.
- Keep and run explicit cleanup-failure controls to prove `drainFailure`
  precedence is unchanged.

No sleep, polling, or probabilistic stress assertion is accepted as the
regression proof. Isolated stress remains a post-fix confidence gate only.

## Scope

Modify only Android `TokenRefreshCoordinator` and its tests. Do not change
refresh policy, retry count, fatal classification, public API, iOS code, or any
deferred runtime finding.
