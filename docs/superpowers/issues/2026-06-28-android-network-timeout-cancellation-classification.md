Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Separate Android caller/transport-close cancellation from OkHttp timeout failures, and add Android wrapped-cancellation classification equivalent to the accepted iOS semantics. Replay-safe GET requests should retry call timeouts, while wrapped cancellation should stop refresh retry and cancellation-sensitive pipeline paths.

## Acceptance criteria

- [x] OkHttp call timeout is surfaced as request failure, not cancellation, when it is not caused by caller cancellation or transport close.
- [x] Replay-safe GET/plain request retries a call timeout and succeeds when the retry succeeds.
- [x] Internal cancellation classifier recursively recognizes `CancellationException` wrapped in network errors.
- [x] Token refresh loading stops on wrapped cancellation without exhausting refresh retries or falling back to stale-token behavior.
- [x] Focused `NetworkPipelineTest` and `TokenRefreshCoordinatorTest` cases pass.

## Blocked by

- `docs/superpowers/issues/2026-06-28-android-network-redirect-contract-parity.md`

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android network submodule commit: `5ec949cceea35bea55adbd91b8df6acb17825e42`.
- Android root submodule pointer commit: `5e2060a`.
- Verified TDD red: nested wrapped cancellation tests failed before recursive cancellation classification.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest --tests com.mavio.network.TokenRefreshCoordinatorTest --tests com.mavio.network.OkHttpTransportTest --rerun-tasks`
- Spec review: PASS.
- Code quality review: no Critical or Important findings. Minor observations were non-blocking.
