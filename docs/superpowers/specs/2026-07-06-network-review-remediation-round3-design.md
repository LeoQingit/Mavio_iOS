# Network Review Remediation Round 3 Design

## Context

The latest ten-agent read-only network review found no P0/P1 issues. The actionable scope for this batch is limited to runtime behavior, release-gate correctness, direct decoder parity, and stale documentation/test-quality cleanup.

This batch intentionally keeps URL/host/path/baseURL input-defense work deferred. In particular, the iOS GCS/Gemini upload URL non-443 port parity issue remains tracked by `docs/superpowers/issues/2026-06-27-ios-upload-url-port-validation-parity.md` and is not implemented here.

## Goals

- Preserve fatal Android auth refresh errors that occur after the last waiter cancels.
- Require an explicit real-backend base URL for release-gate evidence while preserving local manual fallback behavior.
- Align Android direct `ResponseDecoder.decode` cancellation behavior with iOS for wrapped cancellation errors.
- Reconcile stale review/docs/architecture notes that could mislead future audits.
- Keep final cross-repo pins refreshed once to the latest substantive counterpart commits without recursive pin chasing.

## Design

### Android Auth Refresh Fatal Preservation

`TokenRefreshFlight` currently stores task failures in a private `CompletableDeferred`. If the last waiter cancels and the refresh task later throws a fatal `Error` during cancellation or cleanup, no caller may observe that deferred. The fix should make fatal task failure observable by drain paths without changing ordinary waiter cancellation semantics.

The narrow design is to keep waiter cancellation returning `CancellationException`, but make `cancelAndDrain()` await the task/result after cancellation and rethrow fatal task failures. Tests should create a cancellation window where the caller cancels first and a fatal task failure arrives after that cancellation.

### Real Backend Base URL Fail-Closed

Local manual runs may continue to use the shared default backend only through an explicit fallback opt-in. Release-gate mode must require `MAVIO_TEST_BASE_URL` or `MAVIO_REAL_BACKEND_BASE_URL` so CI evidence proves the intended backend was configured.

The shell runner should reject `MAVIO_RELEASE_GATE=1` without an explicit base URL before starting platform phases. The Swift smoke tool and Android real-backend helper should expose the same release-gate behavior for direct invocation.

### Android Direct Decoder Cancellation Parity

iOS `ResponseDecoder.decode` unwraps `NetworkError` values that represent cancellation and throws `CancellationError`. Android should do the equivalent by rethrowing a `CancellationException` when a custom decoder throws `NetworkError.RequestFailed(CancellationException)` or another `NetworkError` classified as network cancellation.

The main Android `EndpointPipeline` already unwraps this later, but direct decoder API behavior should match iOS and should be tested directly.

### Documentation And Test-Quality Cleanup

Historical final-verification issues should not describe old pins as current. The strict-review document should clearly mark its recommended action list as historical when those items were later closed, accepted, or deferred.

The debug proxy wiring note should describe only public API behavior and package-internal test hooks accurately. Architecture diagrams should include `UploadOptions.timeoutProfile` so timeout/session behavior is visible in docs.

Source-shape tests should be narrowed where cheap, but this batch should avoid a broad parser migration unless a specific weak gate is directly in scope.

## Testing

- Android auth coordinator focused tests for fatal task failure after waiter cancellation.
- Android direct response decoder tests for wrapped cancellation.
- iOS runner validator tests and direct shell behavior probes for release-gate base URL failure.
- Swift smoke and Android real-backend helper tests for release-gate explicit base URL requirements.
- Documentation grep checks for stale pin wording and architecture terms.
- Final iOS and Android focused/full gates, followed by read-only multi-agent review.

## Acceptance Criteria

- Android auth refresh fatal task failure is rethrown by drain instead of silently disappearing.
- `MAVIO_RELEASE_GATE=1` without explicit base URL fails before real-backend phases start.
- Local manual fallback remains available outside release-gate mode.
- Android direct decoder wrapped cancellation throws `CancellationException`.
- Stale pin/action/docs wording is reconciled.
- URL/host/path/baseURL input-defense behavior remains unchanged.
- Final validators and affected tests pass.
