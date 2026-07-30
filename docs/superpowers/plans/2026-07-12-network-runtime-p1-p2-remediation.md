# Network Runtime P1/P2 Remediation Plan

Status: complete

## Goal

Resolve the eight confirmed runtime P1/P2 findings in parallel across iOS and Android without changing the explicitly deferred hard-deadline, replay-body-freezing, or diagnostic-string privacy policies.

## Execution

1. Android tracer bullets, one RED/GREEN cycle at a time:
   - preserve a newly committed refresh token when replay budget is exhausted;
   - unwrap standard JVM cancellation wrappers;
   - recompute the remaining transport timeout after request preparation;
   - isolate upload progress observers from the transport write thread;
   - decode a missing nullable `UserView.email` as `null`.
2. iOS tracer bullets, one RED/GREEN cycle at a time:
   - make refresh-flight acceptance and waiter registration atomic;
   - prevent escaped tasks from reusing a finished request lease;
   - preserve direct reactive refresh transport failures;
   - isolate upload progress observers from transport-critical execution.
3. Run focused tests after every tracer bullet, then full network-module suites.
4. Cross-review both implementations for cancellation, exactly-once completion, ownership, and parity regressions.

## Invariants

- An old token receiving its first 401 with no replay budget continues to trigger terminal invalidation.
- No new public API is added unless an existing callback contract cannot express the required behavior.
- Progress remains ordered, terminal `1.0` remains exactly once, and cancellation releases queued callbacks.
- iOS and Android mechanisms may differ, but observable policy must match where the contracts are shared.

## Explicitly Deferred

- A hard wall-clock deadline around arbitrary callback and decoder execution.
- Freezing JSON request bytes across replay when callers provide mutable values or stateful encoders.
- DTO, resumable URL, and endpoint string/reflection privacy hardening.

## Verification

- iOS `swift test`: 598 tests, 0 failures.
- Android `:mavio-network:test --rerun-tasks`: build successful.
- Independent concurrency, lifecycle, timeout, auth, and progress reviews found no remaining P1/P2 in this batch.
- `git diff --check` passed in both network repositories.
