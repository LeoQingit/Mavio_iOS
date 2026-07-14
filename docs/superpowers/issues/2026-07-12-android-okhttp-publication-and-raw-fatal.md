# Preserve Android raw progress fatal ownership

Status: complete

Decision: Keep Option A for continuation publication: retry one transient dispatcher rejection and do not add a persistent-rejection fallback. Preserve late fatal ownership only for raw transport progress; managed progress remains owned by the logical-request mailbox.

## Acceptance criteria

- [x] One transient success-publication rejection retries the reserved continuation.
- [x] Persistent dispatcher rejection adds no fallback dispatcher, thread, or public contract.
- [x] A late raw progress fatal after success is reported uncaught exactly once.
- [x] A late raw progress fatal after transport failure is reported uncaught exactly once without delaying the transport result.
- [x] Managed progress retains failure ownership in its logical mailbox.
- [x] `OkHttpNetworkTransport` awaits the suspend managed-progress quiescence API on failure.
- [x] No public API or dependency is added.

## TDD evidence

- Raw-success RED: restoring plain discard made `successful response reports late raw progress fatal exactly once` fail because no uncaught owner received the fatal.
- Raw-success GREEN: `discardWithFailureFallback` installs a fatal-only owner before transport success returns.
- Raw-failure RED: restoring plain discard made `transport failure does not wait for blocked raw progress fatal` fail because the fatal was lost after the transport result returned.
- Raw-failure GREEN is recorded in the final `OkHttpTransportTest` XML artifact with 1 test, 0 failures, and 0 errors.
- An intermediate concurrent rerun hit a shared-build artifact race
  (`NetworkRequestEpoch.class` disappeared); the stable serial rerun then passed the
  complete `OkHttpTransportTest` suite, 86/86.
- Final main-thread verification ran `./gradlew --no-daemon test --rerun-tasks check`:
  32 suites / 568 tests, 0 failures, 0 errors, 1 existing skip; required tests,
  JaCoCo verification, and critical coverage all passed.

## Implementation notes

- `UploadProgressRequestBody` creates a private mailbox only for raw callbacks. Its fallback method is therefore a no-op for `ManagedUploadProgressCallback` and cannot duplicate logical mailbox ownership.
- On transport failure, an atomic handoff lets the active caller receive a progress failure that arrives before retirement; a later fatal is reported uncaught once after the caller retires.
- `ManagedUploadProgressCallback.awaitQuiescence()` is suspend; the transport calls it directly from the suspend attempt failure path and does not duplicate mailbox draining.

## Files

- `mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- `mavio_ios/docs/superpowers/issues/2026-07-12-android-okhttp-publication-and-raw-fatal.md`

## Blocked by

None.
