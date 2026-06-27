Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Separate Android caller/transport-close cancellation from OkHttp timeout failures, and add Android wrapped-cancellation classification equivalent to the accepted iOS semantics. Replay-safe GET requests should retry call timeouts, while wrapped cancellation should stop refresh retry and cancellation-sensitive pipeline paths.

## Acceptance criteria

- [ ] OkHttp call timeout is surfaced as request failure, not cancellation, when it is not caused by caller cancellation or transport close.
- [ ] Replay-safe GET/plain request retries a call timeout and succeeds when the retry succeeds.
- [ ] Internal cancellation classifier recursively recognizes `CancellationException` wrapped in network errors.
- [ ] Token refresh loading stops on wrapped cancellation without exhausting refresh retries or falling back to stale-token behavior.
- [ ] Focused `NetworkPipelineTest` and `TokenRefreshCoordinatorTest` cases pass.

## Blocked by

- `docs/superpowers/issues/2026-06-28-android-network-redirect-contract-parity.md`
