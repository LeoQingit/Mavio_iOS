# Make cancellation win before iOS refresh cleanup

Status: complete

## What to build

Check the current waiter cancellation before claiming or invoking durable refresh-failure cleanup, including reactive, direct, and terminal reporting helpers.

## Acceptance criteria

- [x] Cancellation after flight failure delivery but before reporting invokes no cleanup callback.
- [x] A non-cancelled terminal failure still reports once.
- [x] Epoch cancellation and `cancelledAfterFailure` retain their existing precedence.

## Blocked by

None - can start immediately.

## Implementation

- All three durable refresh-failure report helpers check current task cancellation before binding or claiming a report gate and again immediately before invoking cleanup.
- `TokenRefreshFailureReportGate` itself rejects cancelled callers at both request-lease mutation entry points, covering pre-binding helpers outside the durable report methods.
- Public `refreshTokenIfNeeded()` covers both a normal delivered `TokenRefreshFlightError` and a plain refresh error whose request task is cancelled before reporting.
- Public reactive `send()` covers the same delivered-flight-failure cancellation boundary after a 401.
- The terminal helper has a direct cancellation boundary test; existing public replay-401 tests continue to prove non-cancelled terminal cleanup is exactly once.

## TDD evidence

- RED: `testRefreshTokenIfNeededCancellationAfterFlightFailureDeliverySkipsCleanup` returned `CancellationError` but observed cleanup count `1`.
- RED: `testCancelledRefreshWaiterCannotBindItsEpochLeaseIntoFailureGate` used a real epoch lease and observed that a cancelled waiter remained strongly retained by the gate; its finished lease also made the otherwise valid session binding impossible to consume.
- GREEN: the four cancellation-before-cleanup regressions pass with cleanup count `0`, and the unclaimed terminal gate remains available.
- GREEN: the real lease is released after request completion, report ownership remains unclaimed, and the original generation binding remains consumable.
- Focused auth/epoch suites: 112 tests, 0 failures.
- Full `swift test` after the report-owner integration: 607 tests, 0 failures.
