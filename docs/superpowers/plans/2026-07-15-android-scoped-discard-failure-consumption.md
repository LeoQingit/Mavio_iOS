# Android Scoped Discard Failure Consumption Plan

> **For agentic workers:** Use subagent-driven development and test-driven
> development. Keep failure ownership local to `TokenRefreshCoordinator`.

**Goal:** Deliver a retired scoped flight's discard failure once to a draining
scope observer without retaining or rethrowing it during later global close.

**Architecture:** Replace the coordinator's bare throwable queue with
scope/flight-owned failure records. Flight cleanup still records failures. A
scoped draining close consumes its own record only after its close completion
actually delivers the failure. Global drain consumes every record that remains.

**Tech Stack:** Kotlin/JVM, kotlinx.coroutines, JUnit, existing auth-session and
required-test helpers.

## Constraints

- Test through `CoordinatedAuthSession.scoped` and `DrainableCloseable` behavior.
- Preserve non-draining scoped close as an unobserved-failure producer.
- Preserve fatal-error precedence and existing suppression ordering.
- Do not infer ownership from exception messages or structural equality.
- Do not add public API or a second failure state machine.

### Task 1: Establish RED and control

- [x] Add a deterministic test where scoped `closeAndDrain()` throws the exact
  discard failure and later global `closeAndDrain()` must succeed.
- [x] Add a control where non-draining scoped `close()` leaves the exact failure
  for later global drain.
- [x] Use real-time bounded waits and cancellation-safe cleanup.

### Task 2: Implement owned consumption

- [x] Tag queued drain failures with their originating scope and flight.
- [x] Consume only the record delivered by scoped drain, under the coordinator
  mutex and only after actual failure observation.
- [x] Leave canceled/non-draining scope observers unconsumed.
- [x] Keep global aggregation and fatal/suppressed ordering unchanged.

### Task 3: Govern and verify

- [x] Add the primary regression identity to `requiredNetworkTests` and its
  independent mirror/count.
- [x] Run focused tests, full `TokenRefreshCoordinatorTest`, required tests, and
  full `:mavio-network:check` serially.
- [x] Run independent concurrency, failure-ownership, test-quality, and
  governance reviews; resolve confirmed in-scope findings.
- [x] Commit Android module, Android parent gitlink, and these task docs with
  exact evidence and commit IDs.
