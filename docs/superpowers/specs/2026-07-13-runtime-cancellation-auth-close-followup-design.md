# Runtime Cancellation, Auth, and Close Follow-up Design

Status: approved

## Scope

This batch fixes six confirmed P1/P2 runtime defects while preserving existing public APIs and retry/auth policy.

Implemented now:

1. iOS collector cancellation must linearize with suspended-task start.
2. iOS cancellation must interrupt non-cancellation failure progress draining.
3. Android upload progress must recover from one transient waiter-dispatch rejection.
4. Android native transient refresh failures must not perform terminal auth cleanup.
5. Android direct response decoding must preserve cancellation/fatal identity through standard JVM wrappers.
6. Android `closeAndDrain()` must join concurrent `close()` finalization and observe the same failure outcome.

Recorded but explicitly deferred:

- A replay-safe file that grows while being snapshotted can exceed the 2 GiB reservation on both platforms.
- iOS opens a new session epoch before old refresh transport is synchronously prevented from starting.
- Retired-session sign-out reads accepted 2xx/401 bodies to EOF on both platforms.

## Design Decisions

### iOS collector start arbitration

Task start and cancellation share the collector lock. Cancellation that wins before start prevents `resume()`; completion, cancellation, and unregister remain exactly-once. User or URLSession callbacks never execute while the lock is held.

### iOS failure-progress cancellation

The failure-drain wait remains bounded by queued default progress, but caller cancellation cancels the relay and wakes the waiter immediately. A cancellation that wins during the drain is returned as `CancellationError`; non-cancellation failure remains authoritative only after the drain completes normally.

### Android progress waiter rejection

Recover only a single transient dispatch rejection using an internal bounded fallback. Persistent rejection remains a terminal configuration error; the implementation must not create an unbounded retry loop or globally replace the configured dispatcher.

### Android auth failure classification

Classification order is fatal, cancellation, native transient transport failure, then terminal refresh failure. `SocketTimeoutException` and `UnknownHostException` do not themselves trigger failure reporting or session clearing in reactive, proactive, and manual refresh entry points. Proactive refresh still uses an available old-token fallback; a later real `401` retains the existing terminal invalidation decision.

### Android decoder wrappers

Before wrapping a decoder failure as `DecodingFailed`, traverse only standard transparent JVM wrappers already recognized by the runtime error utilities. Preserve exact cancellation/fatal identity. Ordinary domain causes remain decoding failures.

### Android close/drain finalization

All first-close paths publish one shared completion outcome. `closeAndDrain()` joins an in-progress `close()` and waits for owned-resource cleanup, then observes the same success or failure. Reentrant close from within drain cleanup remains non-blocking to avoid self-deadlock. No request-callback quiescence guarantee is added.

## Verification

Each task follows strict RED-GREEN-REFACTOR and receives an independent review. Final verification runs focused tests, both full module suites/gates where locally supported, and `git diff --check` in both repositories.
