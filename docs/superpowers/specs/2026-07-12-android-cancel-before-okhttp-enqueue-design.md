# Android Cancel-Before-OkHttp-Enqueue Design

## Goal

Ensure a request whose external cancellation wins completion ownership never
enters OkHttp's dispatcher, while preserving close/enqueue serialization and
exactly-once continuation completion.

## Linearization

Reuse the existing per-attempt `completionLock` as the cancel/enqueue
linearization lock.

- `claimCompletion` already checks and writes the attempt's completion owner
  while holding `completionLock`.
- The final `completed` check and `call.enqueue(callback)` execute together
  while holding the same `completionLock`.
- `call.enqueue` remains inside the existing transport-wide
  `enqueueTransitionLock`, which continues to serialize enqueue against close.

The resulting ordering is:

1. If cancellation claims completion first, enqueue observes `completed` under
   `completionLock`, unregisters the call, and returns without invoking
   `Call.enqueue`.
2. If enqueue obtains `completionLock` first, `Call.enqueue` happens before
   cancellation can claim completion. Cancellation then claims completion and
   invokes `call.cancel()` on the already-enqueued call.

The existing early `completed` check remains as a fast path. The new lock-bound
check is the correctness boundary.

## Lock Ordering

The enqueue path uses:

`enqueueTransitionLock -> lifecycleLock checks -> completionLock`.

External cancellation acquires `completionLock` only for `claimCompletion`,
releases it, and then unregisters under `lifecycleLock`; it never nests
`lifecycleLock` under `completionLock`. Close keeps its existing
`enqueueTransitionLock -> lifecycleLock` order and invokes captured close
callbacks only after releasing those locks. No new reverse lock order is added.

## State And Errors

- `completed.compareAndSet(false, true)` remains the only completion claim.
- No second enqueue/cancellation state machine is introduced.
- Active-call registration and unregistering remain idempotent.
- Enqueue exceptions retain existing cleanup and error mapping.
- Borrowed/owned OkHttp client close behavior is unchanged.

## Tests

Use a real OkHttp `Dispatcher` backed by a blocked single-thread executor. Reuse
`afterClosedCheckBeforeEnqueue` to pause after the old completion check and
before final enqueue.

The RED test must:

1. start `transport.execute` and pause at the hook;
2. cancel the coroutine and prove the captured real call is cancelled;
3. release the hook;
4. assert the request completes with cancellation;
5. assert `Call.isExecuted == false`;
6. assert dispatcher queued/running counts are both zero; and
7. assert the transport active registry is empty.

The current implementation must fail because it invokes `RealCall.enqueue`
after cancellation. A reverse-order regression must confirm that cancellation
after `afterEnqueue` still cancels the already-enqueued call.

Retain existing close-before-enqueue, close-after-final-check, pre-enqueue
completion, enqueue-exception, and exactly-once completion tests.

## Non-Goals

- No new public API.
- No second atomic enqueue state.
- No global serialization of all cancellation handlers.
- No OkHttp configuration or dispatcher-capacity change.
- No iOS change.
