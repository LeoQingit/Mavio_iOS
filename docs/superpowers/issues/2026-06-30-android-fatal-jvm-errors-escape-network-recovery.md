# Android Fatal JVM Errors Escape Network Recovery

Status: complete

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, M3.

Spec: `docs/superpowers/specs/2026-06-30-android-fatal-jvm-errors-escape-network-recovery-design.md`

Plan: `docs/superpowers/plans/2026-06-30-android-fatal-jvm-errors-escape-network-recovery.md`

## What to build

Android network recovery paths must not convert fatal JVM `Error` instances into ordinary network failures, decoding failures, or token refresh retry failures. Recoverable `Exception` instances keep the existing behavior.

## Acceptance criteria

- [x] A fatal `Error` thrown by transport escapes from the pipeline unchanged and is not wrapped in `NetworkError.RequestFailed`.
- [x] A fatal `Error` thrown by response decoding escapes unchanged and is not wrapped in `NetworkError.DecodingFailed`.
- [x] A fatal `Error` thrown by token refresh loading escapes unchanged and is not retried.
- [x] Fatal `Error` instances carried inside `TokenRefreshFlightError` escape instead of entering current-token fallback or terminal unauthorized fallback.
- [x] Fatal `Error` instances thrown during token refresh commit escape instead of being wrapped as commit-stage `TokenRefreshFlightError`.
- [x] Existing cancellation behavior remains unchanged.
- [x] Existing recoverable exception wrapping and retry behavior remains unchanged.
- [x] Focused Android network tests pass.

## Blocked by

None - can start immediately.

## Verification

- RED: transport fatal test failed because a fatal `Error` was wrapped as `NetworkError.RequestFailed`.
- RED: decoder fatal test failed because a fatal `Error` was wrapped as `NetworkError.DecodingFailed`.
- RED: token refresh load fatal test failed because fatal refresh errors did not escape the flight path directly.
- RED: token refresh commit fatal test failed because the commit failure was wrapped as `TokenRefreshFlightError`.
- RED: proactive coordinated refresh fatal flight test failed because the fatal underlying error was hidden behind current-token fallback.
- RED: reactive coordinated refresh fatal flight test failed because the fatal underlying error became terminal `Unauthorized`.
- GREEN focused: `./gradlew :mavio-network:test --tests ...` passed for all seven fatal-error focused tests.
- GREEN regression: `./gradlew :mavio-network:test` passed.

## Completion notes

- Business recovery catches now use `Exception` where wrapping/retry is intended.
- Cleanup-only `Throwable` catches remain in close/cancel/deferred completion paths so existing cleanup semantics are preserved.
- `EndpointPipeline` now throws fatal `Error` values carried inside `TokenRefreshFlightError` before refresh fallback or failure reporting decisions.
