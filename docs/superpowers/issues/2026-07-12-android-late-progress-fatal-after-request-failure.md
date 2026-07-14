# Preserve Late Android Progress Fatal After Request Failure

Status: complete

## What to build

When status handling or decoding has already selected an ordinary request error,
retain that primary result while still giving a distinct late managed-progress JVM
fatal an exactly-once uncaught owner.

## Acceptance criteria

- [x] The ordinary status/decoder failure remains caller-visible.
- [x] A distinct late progress `Error` is reported uncaught exactly once.
- [x] The same fatal is not both thrown and reported.
- [x] Cancellation retains the existing nonblocking late-fatal fallback.

## TDD evidence

- RED: a blocked upload observer threw a wrapped `Error` after decoding failed; the
  decoder failure reached the caller and the fatal had no owner.
- GREEN: `MonotonicUploadProgress.cancel(primaryError)` consumes the mailbox result,
  skips the primary fatal by identity, and reports only a distinct late fatal.
- Both `NetworkClient.send` and direct `EndpointPipeline.send` pass their selected
  primary error into cleanup.
- The focused decoder-failure and terminal-saturation regressions passed together.
- Final module verification passed `test --rerun-tasks check`: 32 suites / 572 tests,
  0 failures, 0 errors, and 1 existing real-backend skip. Required tests, JaCoCo
  verification, critical coverage, and cross-repository diff hygiene passed.

## Files

- `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

## Blocked by

None.

## Follow-up evidence

- RED: a production `NetworkClient.send` selected a decoder-wrapped JVM fatal while
  initial progress remained blocked; cancelling while `cancel(primaryError)` awaited
  mailbox cleanup made the request expose `CancellationException` instead.
- GREEN: `MonotonicUploadProgress.cancel(primaryError)` now captures the primary fatal
  before its cancellable wait. Cancellation installs the existing nonblocking
  late-fatal fallback, then throws that selected fatal; ordinary primary errors retain
  cancellation precedence.
- A production `NetworkClient.send` saturation regression first drains `0.0`, then
  occupies both shared progress workers before successful terminal emission and
  requires exactly `[0.0, 1.0]`. This distinguishes the idle-mailbox rule from the old
  `deliveryStarted` rule that dropped terminal progress after any prior delivery.
- `docs/android-network-contract.md` now defines terminal fallback whenever the
  successful request mailbox is idle, including after prior delivery.
- Focused RED ran 2 tests / 1 expected failure: the fatal race observed
  `CancellationException`; the idle-mailbox saturation regression passed in the
  shared tree. Focused GREEN ran the same 2 tests with 0 failures.
- Final focused ownership verification ran 5 tests with 0 failures, including
  ordinary cancellation precedence and both active-caller and cancelled-caller
  late-fatal ownership cases.
- The fatal-race test releases its deliberately blocked callback and waits for the
  shared executor idle barrier before returning, preventing global progress-worker
  state from leaking into later fixture tests.
- A final serial module gate passed 32 suites / 572 tests with 0 failures, 0 errors,
  and 1 existing skip; required tests, JaCoCo, and critical coverage passed.
- Final-review P1 RED: after cancellation interrupted cleanup, the selected decoder
  fatal reached the caller, then the blocked progress callback released the same fatal
  instance into the generic fallback and reported it uncaught a second time.
- GREEN makes the cancellation fallback primary-fatal-aware: the already delivered
  instance is consumed, while a distinct late fatal still uses the existing uncaught
  owner. The exact regression passed and the complete 572-test module gate remained
  green with required tests, JaCoCo, and critical coverage.
