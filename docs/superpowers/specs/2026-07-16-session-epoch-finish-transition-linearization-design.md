# Session Epoch Finish/Transition Linearization Design

Status: approved

## Goal

Close the dual-platform race that lets a request finish its epoch lease after
session transition has already closed admission but before the controller has
retired the detached lease. A request from the retired account must not cross
that transition and return a result.

## Chosen semantics

Lease finish and session transition use the session epoch controller lock as
their single linearization point:

- If finish acquires the controller lock first, the request is complete in the
  old epoch and may return successfully. The later transition does not retire
  that completed lease.
- If transition acquires the controller lock first, it retires the lease before
  detaching it. A later finish is a no-op and the request observes cancellation.

This is ordering model A approved by the maintainer. The design does not track
whether the caller's executor has physically resumed after a successful return.
Session transitions continue not to wait for old work to drain.

## Architecture

Keep the existing controller and lease types, public/SPI protocols, and native
cancellation mechanisms. The controller remains the registry owner. The lease
retains its small private state lock for active, retired, and finished state,
but it may no longer mark itself finished before consulting the controller.

The only lock order is:

```text
session epoch controller lock -> lease state lock
```

No path may acquire the controller lock while holding the lease state lock.
Cancellation callbacks and Android `Job.cancel` calls run only after both locks
have been released.

## Lease finish

Each lease keeps its registry identity and a controller-owned finish callback.
Calling `finish()` asks the controller to settle that exact lease. While holding
the controller lock, the controller verifies that the registry still maps the
identity to the same lease instance, asks the lease to change active to
finished, and removes the registry entry. Repeated finish calls and finish after
retirement do nothing.

The lease must not first change itself to finished and then call the controller;
that is the current race. The controller callback is invoked without holding the
lease state lock, preventing reverse lock acquisition.

If transition won but its collected outside-lock cancellation has not run yet,
the losing `finish()` must synchronously publish the retirement recorded in the
lease before returning. The retired state therefore retains its native
cancellation closure or Job. The invocation happens after controller settlement
and outside both locks; the transition's later duplicate invocation is
idempotent.

The production request-lifetime wrapper settles its owned lease before it
delivers the operation outcome, then checks the existing retirement evidence.
This post-settlement fence is not a second acknowledgement state machine: it
only exposes which side already won the controller-owned finish/transition
linearization. A transition-winning request cannot return its stale success or
ordinary failure to the new session.

## Transition and close

While holding the controller lock, `beginTransition` and `close`:

1. close request admission by changing the controller state;
2. mark every registered active lease retired and collect its cancellation
   action or Job;
3. remove the retired leases from the registry; and
4. release the controller lock.

They then invoke the collected cancellation work outside the lock. A late
cancellation registration sees the remembered retired state and cancels
immediately, preserving the existing contract.

Transition remains idempotent while already transitioning. Close remains
permanent. The Android-specific closed-epoch behavior and stale transition
tokens remain unchanged.

## Deterministic tests

Each platform adds an internal test-only transition barrier at the point after
admission closes but before registered leases are marked retired. The TDD cycle
first places the barrier in the old outside-lock gap so the regression test can
prove the bug: concurrent finish completes while transition is paused and the
lease escapes retirement. The fix moves the same barrier and retirement work
inside the controller lock.

The final regression test performs this ordering:

1. acquire a lease and install native cancellation;
2. start transition and pause at the barrier;
3. concurrently call finish;
4. assert finish cannot complete while transition owns the controller lock;
5. release transition; and
6. assert finish completes as a no-op, the lease is inactive, cancellation ran
   exactly once, and the registry is empty.

An inverse control finishes the lease before transition and asserts that the
completed lease is not cancelled. Existing tests continue to cover late
registration, finish idempotency, stale transitions, close, and epoch reopening.

The test barrier is internal and optional, has no app-facing API, and performs
no work in production construction.

## Cross-platform parity

iOS uses `NSLock` and returns cancellation closures for invocation after the
controller unlocks. Android uses `ReentrantLock` and returns registered `Job`
instances for cancellation after unlock. The mechanisms remain native, while
the observable ordering and test scenarios are identical.

No shared JSON fixture is needed because this is a concrete concurrency
interleaving rather than a serial input/output decision table. Exact mirrored
test intent and required-test registration provide the parity guard.

## Compatibility and exclusions

- No public or stable SPI signature changes.
- No new dependency, queue, actor, coroutine scope, or state machine.
- No waiting for request drain during account switch or sign-out.
- No changes to token generation, refresh policy, retry behavior, upload
  progress, timeout policy, URL validation, logging, TLS, or response bodies.

## Verification

Both deterministic tests must be observed failing against the old ordering and
passing after the controller-owned settlement is implemented. Run focused app
epoch tests first, then the existing request-epoch and session-epoch contract
tests, complete iOS package/app and Android module gates, and an independent
review of the dual-platform diff.
