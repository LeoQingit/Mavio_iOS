# Android Coroutine Dispatcher Support Boundary Design

## Context

Android transport and upload-progress publication currently retry
`CancellableContinuation.completeResume(token)` once when a caller-supplied
dispatcher throws `RejectedExecutionException`. A dispatcher that throws again
still strands the reserved continuation, while retaining and retrying the token
indefinitely would depend on internal coroutine behavior and can leak forever.

The locked kotlinx-coroutines 1.9.0 `Executor.asCoroutineDispatcher()` adapter
already handles a closed executor itself: it cancels the affected coroutine and
routes cleanup through `Dispatchers.IO`. Production does not need a second Mavio
retry layer for that supported case.

## Decision

Mavio suspending APIs support standard coroutine dispatchers, including a closed
`Executor.asCoroutineDispatcher()` and its kotlinx-defined cancellation/fallback
semantics. An arbitrary custom dispatcher whose `dispatch()` implementation
throws is an unsupported caller configuration; Mavio does not promise terminal
delivery for it and does not retain or retry a reserved continuation token.

This is an Android implementation support boundary, not a new public API and not
an iOS parity requirement. iOS behavior is unchanged.

## Runtime Design

### OkHttp transport publication

- Keep the existing completion-owner arbitration and `tryResume` reservation.
- Invoke `completeResume(token)` once.
- Preserve the existing one-time uncaught reporting for JVM `Error` values.
- Do not catch and retry `RejectedExecutionException`.
- Do not translate dispatcher rejection into `NetworkError.RequestFailed`.

### Upload progress mailbox

- Resume state waiters once with the stable `CancellableContinuation.resume`
  API already used elsewhere in the mailbox.
- Remove the mailbox's internal-coroutines opt-in for this path.
- Do not add a worker, retry queue, backoff loop, or retained token owner.

## Tests And Governance

- Replace custom one-rejection recovery tests with deterministic closed-standard-
  executor tests for transport success, transport failure, and terminal upload
  progress.
- The success case must finish with cancellation and no delivered HTTP result.
- The failure case must preserve `NetworkError.RequestFailed` and its
  `IOException` cause.
- The mailbox must deliver terminal progress, finish its waiter with
  cancellation, emit no uncaught rejection, and return to executor idle.
- Add source-policy sentinels that reject a future manual dispatcher retry in
  transport and reject `completeResume` in the mailbox state-waiter path.
- Register all five regressions in `requiredNetworkTests`; `check` must continue
  to depend on that required gate.
- Record the support boundary in `docs/android-network-contract.md`.

## Rejected Alternatives

- Unbounded same-token retry: permanent rejection creates an unbounded retained
  continuation and result leak.
- Bounded retry: only moves the failure threshold and still strands the caller.
- Undispatched fallback: violates caller dispatcher affinity and reentrancy.
- New completion-executor API: disproportionate for a configuration outside the
  supported dispatcher contract; reconsider only if product requirements change.

## Constraints

- No public API signature changes.
- No new thread, executor, queue, dependency, or background retry owner.
- Preserve current transport exactly-once arbitration, cancellation cleanup,
  fatal reporting, response ownership, and upload terminal-progress semantics.
- Standard closed-executor behavior is owned by kotlinx-coroutines 1.9.0.
- Binding project exclusions remain unchanged.

## Acceptance

The change is complete when the focused RED/GREEN evidence exists, all five
regressions are mandatory, the nested Android network gate and parent Android
gate pass, and an independent reviewer approves the implementation.
