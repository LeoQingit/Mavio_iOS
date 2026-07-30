# Session Epoch Outcome/Finish Transition Linearization Design

Status: approved, amended after final review

## Goal

Close the dual-platform race that lets a request finish its epoch lease after
session transition has already closed admission but before the controller has
retired the detached lease. A request from the retired account must not cross
that transition and return a result.

## Chosen semantics

Outcome delivery and lifetime cleanup are separate operations that use the
same session epoch controller lock for different purposes:

- The final `checkActive()`/`ensureActive()` before exposing a success or
  ordinary failure is the outcome-commit linearization point. If commit wins,
  that outcome may be delivered even when transition later wins before the
  lifetime's final `finish()`. If transition wins, commit fails with native
  cancellation and the old outcome is not delivered.
- `finish()` remains the lifetime-cleanup linearization point. It runs only
  after the owner has closed and every inherited or detached borrow has
  drained. Finish-first removes the exact lease; transition-first retires it
  and makes later finish a no-op.

This amendment is required because a parent request may validly return while a
detached child still borrows the same lifetime. Waiting for every borrow would
change that established behavior and could hang parent delivery. Session
transitions continue not to wait for old work to drain.

## Architecture

Keep the existing controller and lease types, public/SPI protocols, and native
cancellation mechanisms. The controller remains the registry owner. The lease
retains its small private state lock for active, retired, and finished state.
Both its existing activity check and finish callback consult the controller;
no public or stable SPI signature changes.

The only lock order is:

```text
session epoch controller lock -> lease state lock
```

No path may acquire the controller lock while holding the lease state lock.
Cancellation callbacks and Android `Job.cancel` calls run only after both locks
have been released.

## Outcome commit

The concrete app lease routes its existing `checkActive()`/`ensureActive()` to
the controller without first taking the lease lock. Under the controller lock,
the controller verifies all of the following:

1. admission is still open for the lease epoch;
2. the registry identity still maps to the same lease instance; and
3. the lease is still active under the controller-to-lease lock order.

A successful check commits only the current outcome; it does not finish,
detach, or otherwise mutate the shared lifetime. A failed check releases the
controller lock, synchronously publishes the retained native retirement
identity if transition already retired the lease, and then throws native
cancellation. This preserves authoritative-failure handling that depends on
retirement evidence while keeping callbacks and `Job.cancel` outside locks.

The existing final activity checks in the iOS and Android request wrappers are
the commit calls. Caller cancellation remains checked first. Fatal Android VM
errors remain dominant. The post-settlement retirement fence introduced by the
first correction is removed because it would reject an outcome whose commit
already won before a later transition.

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

The amended outcome regression keeps a detached/inherited borrow alive while
the parent reaches its final activity check. It pauses transition after the
controller has retired the lease but before the normal outside-lock
cancellation loop. The final check must block behind the controller lock and,
after transition releases it, synchronously publish retirement and throw
cancellation. The inverse control commits first, then allows transition before
final lifetime drain, and proves the already-committed outcome remains
deliverable. Both tests use explicit start handshakes rather than timing alone.

The earlier tests that required finish-time retirement to reject an outcome are
replaced: that expectation conflicts with the approved outcome-commit ordering.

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

Both detached-borrow outcome tests must be observed failing against the current
lease-local activity checks and passing after controller-owned outcome commit
is implemented. Run focused app epoch tests first, then the existing request-
epoch and session-epoch contract tests, complete iOS package/app and Android
module gates, and an independent review of the dual-platform diff. The existing
`AppNetworkEnvironmentProvider.swift` per-file coverage threshold remains an
explicitly accepted exclusion and does not block this concurrency issue.
