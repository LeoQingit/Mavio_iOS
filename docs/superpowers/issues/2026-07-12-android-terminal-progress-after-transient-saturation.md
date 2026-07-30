# Preserve Android Terminal Progress After Transient Saturation

Status: complete

## What to build

Keep successful terminal `1.0` deliverable when the mailbox previously delivered an
intermediate value, is now idle, and the bounded global progress executor is occupied.

## Acceptance criteria

- [x] Earlier delivery does not disable a later terminal fallback.
- [x] Inline fallback is used only while this mailbox is not running a callback.
- [x] Intermediate progress remains best effort.
- [x] No queue, thread, dispatcher, or public API is added.

## TDD evidence

- RED: after deterministic delivery of `0.0`, two unrelated callbacks occupied both
  workers and terminal dispatch produced only `[0.0]`.
- GREEN: dispatch rejection records terminal fallback whenever this mailbox is idle;
  `emitTerminalAndAwait()` no longer rejects fallback because of historical delivery.
- The deterministic regression now observes exactly `[0.0, 1.0]` while both workers
  remain occupied.
- The focused decoder-failure and terminal-saturation regressions passed together.
- Final module verification passed `test --rerun-tasks check`: 32 suites / 572 tests,
  0 failures, 0 errors, and 1 existing real-backend skip. Required tests, JaCoCo
  verification, critical coverage, and cross-repository diff hygiene passed.

## Files

- `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- `mavio_android/docs/android-network-contract.md`

## Blocked by

None.

## Follow-up evidence

- A production `NetworkClient.send` regression now proves successful decoding emits
  `[0.0, 1.0]` when both shared workers become occupied after the initial callback.
- Both new saturation tests wait for the executor idle barrier during teardown.
- A final serial module gate passed 32 suites / 572 tests with 0 failures, 0 errors,
  and 1 existing skip; required tests, JaCoCo, and critical coverage passed.
