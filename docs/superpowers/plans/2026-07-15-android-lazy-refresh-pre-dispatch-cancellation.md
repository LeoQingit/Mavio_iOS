# Android Lazy Refresh Pre-Dispatch Cancellation Plan

> **For agentic workers:** Use subagent-driven development and test-driven
> development. Keep the production change local to refresh-flight lifecycle
> ownership.

**Goal:** Ensure caller cancellation cannot retain or later revive an Android
refresh flight that never reached its lazy task operation.

**Architecture:** A new flight is not visible until its first waiter already
owns it. All suspension after registration is covered by one cancellation
cleanup path. Job termination is the single bridge that makes the independent
result terminal and schedules idempotent flight cleanup, including cancellation
after lazy start but before coroutine-body entry. A cleanup completion is
awaitable by drain paths. Flight-ID checks prevent old cleanup from removing a
newer same-scope flight.

**Tech Stack:** Kotlin/JVM, kotlinx.coroutines, JUnit, existing
`TokenRefreshCoordinator` testing hooks and required-test registry.

## Global constraints

- Exercise supported `refresh(loader, scope)` behavior, not source shape.
- Preserve single-flight sharing, commit authorization, fatal-error handling,
  reentrant close, and scoped-close semantics.
- Never acquire the coordinator mutex while holding the flight mutex.
- Do not start the refresh loader merely to make canceled lazy cleanup run.
- Do not use `withTimeout`'s `CancellationException` as evidence that a refresh
  itself terminated; bound join first, then assert the real failure separately.
- Add no public symbol or speculative lifecycle abstraction.

### Task 1: Establish a deterministic public-behavior RED

- [x] Suspend the first new-flight caller after registration and cancel it.
- [x] Prove the old code retains/reuses the stale flight by checking that a
  second same-scope refresh does not exclusively use its own loader.
- [x] Assert the canceled loader never starts or commits and the replacement
  refresh completes with its own result.

### Task 2: Close publication and cancellation windows

- [x] Give a newly created flight its first waiter before publishing it in
  `inFlights`.
- [x] Move post-registration hook/open checks under the waiter cleanup region.
- [x] Make every Job terminal state complete the independent result terminal,
  including a lazy job canceled after start but before body entry.
- [x] Run flight-ID guarded cleanup exactly once outside the flight mutex and
  expose an awaitable cleanup completion to drain paths.
- [x] Move cancellation out of the flight mutex if terminal observation can
  synchronously re-enter lifecycle cleanup.

### Task 3: Lock concurrency and governance behavior

- [x] Add a concurrent-join regression proving one canceled waiter cannot
  displace a surviving waiter or duplicate load/commit.
- [x] Add a controlled-dispatcher regression proving close/drain cannot return
  while a started-but-not-entered flight leaves its refresh waiter suspended.
- [x] Register both independent P1 regression identities in
  `requiredNetworkTests` and update the independent expected-count validator.
  The exact identities are
  `canceling first waiter before lazy refresh dispatch releases flight()` and
  `drains finish started but not entered lazy refresh cancellation and cleanup()`.
- [x] Run focused tests and the full coordinator class.

### Task 4: Verify, review, and integrate

- [x] Run `requiredNetworkTests` and full `:mavio-network:check` serially.
- [x] Run independent runtime-concurrency, test-quality, and governance reviews;
  resolve every confirmed in-scope finding.
- [x] Commit the Android module (`f7f03a6`), advance the Android parent gitlink
  (`837e7bf`), then close
  this issue/plan with exact evidence and commit IDs.
