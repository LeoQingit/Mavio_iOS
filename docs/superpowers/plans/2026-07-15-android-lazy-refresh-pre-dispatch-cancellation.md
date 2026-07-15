# Android Lazy Refresh Pre-Dispatch Cancellation Plan

> **For agentic workers:** Use subagent-driven development and test-driven
> development. Keep the production change local to refresh-flight lifecycle
> ownership.

**Goal:** Ensure caller cancellation cannot retain or later revive an Android
refresh flight that never reached its lazy task operation.

**Architecture:** A new flight is not visible until its first waiter already
owns it. All suspension after registration is covered by one cancellation
cleanup path. The final pre-dispatch waiter transitions the flight to canceled
and invokes an idempotent lifecycle completion outside the flight mutex; a
started operation continues to own its existing `finally` completion. Flight-ID
checks prevent old cleanup from removing a newer same-scope flight.

**Tech Stack:** Kotlin/JVM, kotlinx.coroutines, JUnit, existing
`TokenRefreshCoordinator` testing hooks and required-test registry.

## Global constraints

- Exercise supported `refresh(loader, scope)` behavior, not source shape.
- Preserve single-flight sharing, commit authorization, fatal-error handling,
  reentrant close, and scoped-close semantics.
- Never acquire the coordinator mutex while holding the flight mutex.
- Do not start the refresh loader merely to make canceled lazy cleanup run.
- Add no public symbol or speculative lifecycle abstraction.

### Task 1: Establish a deterministic public-behavior RED

- [ ] Suspend the first new-flight caller after registration and cancel it.
- [ ] Prove the old code retains/reuses the stale flight by checking that a
  second same-scope refresh does not exclusively use its own loader.
- [ ] Assert the canceled loader never starts or commits and the replacement
  refresh completes with its own result.

### Task 2: Close publication and cancellation windows

- [ ] Give a newly created flight its first waiter before publishing it in
  `inFlights`.
- [ ] Move post-registration hook/open checks under the waiter cleanup region.
- [ ] Explicitly complete a final-waiter pre-dispatch cancellation exactly once,
  outside the flight mutex, using existing flight-ID guarded cleanup.
- [ ] Keep the normal started-task `finally` path authoritative.

### Task 3: Lock concurrency and governance behavior

- [ ] Add a concurrent-join regression proving one canceled waiter cannot
  displace a surviving waiter or duplicate load/commit.
- [ ] Register the exact primary regression identity in `requiredNetworkTests`
  and update its independent expected-count validator.
- [ ] Run focused tests and the full coordinator class.

### Task 4: Verify, review, and integrate

- [ ] Run `requiredNetworkTests` and full `:mavio-network:check` serially.
- [ ] Run independent runtime-concurrency, test-quality, and governance reviews;
  resolve every confirmed in-scope finding.
- [ ] Commit the Android module, advance the Android parent gitlink, then close
  this issue/plan with exact evidence and commit IDs.
