# Preserve native transient errors from direct iOS auth integrations

Status: complete

## What to build

Recognize native transient networking failures from public direct auth integrations without converting them into terminal auth invalidation.

## Acceptance criteria

- [x] Native timeout and connectivity errors do not invoke terminal refresh cleanup.
- [x] The original transient failure remains observable.
- [x] Unauthorized and genuinely unknown local auth failures preserve existing terminal behavior.

## Blocked by

None - can start immediately.

## TDD evidence

- RED (isolated clean-`HEAD` package worktree): `swift test --filter EndpointAuthPolicyTests/testPlainPublicAuthSessionForceRefreshNativeTransientFailurePreservesOriginalWithoutInvalidation` failed `1/1` with four assertions: both `.timedOut` and `.notConnectedToInternet` were replaced by the original `401`, and refresh-failure cleanup ran once instead of zero times.
- GREEN: the same public `send()` test passed `1/1` after auth refresh reused `TransportRetryPolicy.isTransientTransportFailure(_:)`, rethrowing each native `URLError` unchanged without cleanup.
- Terminal controls: direct public-auth unauthorized and unknown local refresh failure tests passed `2/2`, retaining terminal cleanup behavior.
- Public-path regression: `swift test --scratch-path /tmp/mavio-network-verify-build --filter EndpointAuthPolicyTests/testPlainPublicAuthSessionForceRefresh` passed `5/5`.
- Focused regression: `swift test --filter EndpointAuthPolicyTests` passed `99/99`.
- Earlier concurrent shared-workspace runs exposed unrelated progress and timing failures while
  the auth suite remained `98/98`. After those parallel builds exited, a clean main-workspace
  `swift test` passed the complete package suite `614/614`, including all runtime fixtures.
- Diff check: `git diff --check` passed.

## Proactive cancellation precedence follow-up

- RED: the public proactive `send()` test `testPlainPublicAuthSessionCancelledProactiveRefreshWinsOverNativeTransientFailure` failed `1/1`, exposing native `.timedOut` after the custom auth callback cancelled its task.
- GREEN: one `Task.checkCancellation()` before the proactive catch rethrows its error made cancellation win without changing non-cancelled transient, unauthorized, or unknown-local-error behavior.
- Regression: `EndpointAuthPolicyTests` passed `99/99`. One full-suite run had two non-auth `NetworkPipelineTests` failures; the isolated suite immediately passed `260/260`, and the subsequent full run passed `615/615`.

## Files changed

- `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- `docs/superpowers/issues/2026-07-12-ios-native-transient-refresh-error.md`
