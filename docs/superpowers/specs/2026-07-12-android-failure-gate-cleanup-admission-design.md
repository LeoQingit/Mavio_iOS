# Android Failure-Gate Cleanup Admission Design

## Goal

Ensure that once a request atomically wins terminal refresh-failure reporting,
Android production auth cleanup cannot be lost because that request is cancelled
before cleanup owns the session-transition path.

## Scope

This design fixes the production path shared by `MavioNetwork` and
`mavio-app-networking`. It does not add a general hard-wall or lifetime policy
for arbitrary third-party callbacks, and it does not change retry, refresh, or
terminal-invalidation classification.

## Linearization Rule

`TokenRefreshFailureReportGate.claimReportIfNeeded(requestEpochLease)` is the
single ownership linearization point.

- Before the gate is claimed, cancellation or a stale request lease prevents
  ownership.
- The existing lease checks before locking and immediately before setting
  `hasReported` remain in place.
- Once `hasReported` is set under the gate lock, ownership is irrevocably
  transferred to that caller for the current refresh flight.
- The claim operation must not throw a new cancellation after setting
  `hasReported`; otherwise the gate can remain reported without a cleanup owner.
- Epoch and session-generation fences, rather than a post-claim lease check,
  prevent a stale owner from clearing a replacement session.

## Cleanup Admission

When the built-in `AppAuthSessionCoordinator` contextual failure handler
receives a non-null, already-claimed failure-report gate, it immediately enters
a `NonCancellable` region and runs the existing cleanup admission and
finalization path. This covers:

1. acquiring or joining `sessionTransitionMutex`;
2. reading the current session snapshot;
3. consuming the gate's epoch/generation binding;
4. beginning or joining the epoch transition;
5. registering `pendingRefreshFailureClear`;
6. completing the already-durable clear/finalization behavior.

The existing checks for coordinator closure, current scope epoch, open epoch,
session generation, and gate binding remain authoritative. A winner from a
retired epoch therefore finishes as a no-op and cannot clear a replacement
account.

This shielding is confined to the built-in app coordinator's non-null gate
path. Gate-null public cleanup keeps its current cancellation behavior, and the
framework does not impose non-cancellable execution on arbitrary custom auth
handlers.

## Caller Cancellation

Cancellation still belongs to the request caller. After the shielded built-in
cleanup returns, the handler checks the original coroutine context and throws
`CancellationException` when cancellation was requested. Thus cleanup is
durable, while the cancelled request does not produce a normal result.

## Failure Behavior

- Cleanup remains exactly once per failure-report gate.
- Same-flight losers cannot replace or duplicate the winner.
- Cleanup failures retain the existing propagation and finalization behavior.
- Coordinator close and account/session epoch changes retain their existing
  fencing behavior.

## Tests

The TDD regression test must deterministically:

1. hold the session-transition path with another operation;
2. let a terminal request claim its failure-report gate;
3. cancel the winner while cleanup is waiting for admission;
4. release the transition owner;
5. prove that the old session is cleared and login is required exactly once;
6. prove that the winner still completes with cancellation.

A second regression test must replace the account/session epoch during the
same window and prove that the cancelled stale winner cannot clear the newer
session.

A gate-level regression test must retire the request lease immediately after
the final pre-claim lease check and prove both properties: the claim remains
owned rather than becoming an ownerless reported gate, and downstream
epoch/generation fencing prevents stale cleanup from mutating the replacement
session.

Focused tests run first for red/green evidence, followed by the complete
`mavio-app-networking` and `mavio-network` verification gates.

## Non-Goals

- No transferable or rollback-capable gate ownership state machine.
- No detached cleanup task or new long-lived coroutine scope.
- No change to iOS behavior in this task.
- No change to excluded callback/decode hard-deadline policy.
