# Network Review P1/P2 Remediation Design

Date: 2026-07-04

## Scope

Fix the actionable findings from the latest multi-agent review across the iOS and Android network stacks. URL/host/path/baseURL input-defense items remain deferred by prior decision.

## Design

1. Secret handling uses file-path handoff end-to-end for real-backend runners. Raw verification-code environment variables are read once, written to `0600` temp files, scrubbed from child process environments, and replaced with `MAVIO_*_VERIFICATION_CODE_FILE` for iOS CLI smoke, Android JVM smoke, iOS XCTest, and Android instrumentation.
2. Android retry/replay behavior has one replay-safety source of truth. Automatic retry delegates to `EndpointReplayRules`, 401 replay checks remaining logical budget before starting, and OkHttp per-call timeout is clamped to the remaining logical budget.
3. CI gates fail closed for false-green cases. Secret-bearing workflow runs the config validator, coverage cleanup uses configurable TERM-to-KILL grace, and all-skip gate configurations fail unless a script has performed at least one non-skipped phase.
4. Fatal JVM `Error` is never downgraded to ordinary failure. Android close aggregation preserves fatal errors as primary, and real-backend lifecycle steps rethrow `Error`.
5. Shared fixture drivers fail hard on unknown enum-ish values and assert failure classifications, not only absence of success.
6. Items needing API/product decisions are tracked as blocked, not silently changed: Android auth ownership, iOS auth close/drain, raw iOS URLSession public surface, backend streaming summary, URL/baseURL allowlist.

## Acceptance Criteria

- No raw verification code is passed to child phases as `MAVIO_TEST_VERIFICATION_CODE` or `MAVIO_REAL_BACKEND_VERIFICATION_CODE`.
- Android retry/replay cannot start after logical budget is exhausted and cannot retry endpoints disallowed by replay rules.
- CI validators catch fixed cleanup sleeps, missing real-backend validator, and all-skip false-green configurations.
- Fatal JVM `Error` is rethrown as fatal in close and real-backend step paths.
- Header/upload-progress fixture tests fail on unknown values and assert failure type semantics.
- Existing focused iOS/Android unit tests and CI validator pass.
