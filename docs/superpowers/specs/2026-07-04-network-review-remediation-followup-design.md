# Network Review Remediation Follow-up Design

## Goal

Close the actionable findings from the July 4 multi-agent review without expanding into the deferred URL/host/path/baseURL input-defense backlog.

## Scope

Implement now:

- Make `network-unit` CI configuration validation runnable on a clean GitHub runner.
- Keep Android bundled contract fixtures synchronized with the shared iOS fixture schema.
- Align iOS retry budget semantics with Android so retry attempts cannot receive a fresh full timeout after the logical budget is nearly exhausted.
- Align iOS automatic transient retry semantics with Android: `.automatic` may retry endpoints whose replay policy is `.replaySafe`.
- Harden real-backend test cleanup for coroutine cancellation, direct instrumentation aliases, emulator/simulator cleanup, and raw temp output files.

Track but do not implement now:

- Gradle dependency verification metadata.
- Source-controlled Android SHA pin instead of mutable GitHub repository variables.
- Parent-process disposable-account cleanup after process-level timeout.
- Android auth ownership policy.
- iOS raw transport public API policy.
- Android public retained response-body API surface.

## Design

### CI and Script Gates

`network-unit` must run the existing network CI validator after both the iOS and Android repositories exist in the workspace. This preserves the validator's current broad coverage rather than splitting it into partial validators.

The real-backend scripts must treat temp files that may contain unredacted stdout/stderr as secret-bearing artifacts. The timeout helper will register a per-call cleanup path before returning or propagating termination.

### Runtime Retry Parity

Android already passes the remaining logical budget into each prepared request and clamps OkHttp `callTimeout`. iOS will apply the same observable contract by creating retry-specific session configuration with request/resource timeout capped to the remaining budget. The cap applies to retry attempts and 401 replay attempts, including upload timeout profiles.

`EndpointTransportRetryPolicy.automatic` will use replay rules on both platforms. The shared retry fixture must include `automatic + replaySafe` coverage so the behavior cannot drift.

### Real-Backend Test Cleanup

Android real-backend tests will use explicit test timeouts longer than the shell phase budget and run cleanup under `NonCancellable`. Direct Android instrumentation will accept both `MAVIO_TEST_VERIFICATION_CODE_FILE` and `MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE`.

The cross-platform runner will shut down emulators with a bounded device-level shutdown first, then fall back to process termination. The iOS real-backend runner will track simulators it creates and delete them during cleanup.

### Fixtures

Android bundled fixtures remain supported for standalone runs, but they must match the shared fixture schema. The bundled `upload-progress.json` will gain `expectedFailure`, and tests will keep failing hard on unknown or missing schema fields.

## Validation

- iOS package focused retry/fixture tests.
- Android focused runtime/fixture/real-backend unit tests.
- CI validator and shell syntax checks.
- Negative all-skip script probes.
- Multi-agent read-only review after implementation.

