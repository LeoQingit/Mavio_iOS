# MavioNetwork Final Review Remediation Issues

Status: complete

## 1. AFK: Centralize Path Safety

- [x] Tests cover encoded separators and decoded dot segments for `MavioPath`, `ExternalDestination`, and `NetworkEnvironment`.
- [x] One internal helper owns the policy.
- [x] Local duplicate validators are removed.
- [x] Raw backslash separators are rejected.

## 2. AFK: Explicit Debug Proxy and Reachable Session Configuration

- [x] `makeCustomSession` no longer accepts `isDebugMode`.
- [x] DEBUG proxy trust requires explicit delegate injection.
- [x] Default `NetworkClient.init` accepts `SessionConfiguration`.
- [x] App wiring no longer derives insecure proxy behavior from `environment.isDebug`.

## 3. AFK: Compile Probe Gating and Lifetime Documentation

- [x] Swift build compile probe is skipped unless `RUN_COMPILE_PROBES=1`.
- [x] Public docs explain long-lived client reuse and refresh single-flight scope.
- [x] Wiring notes no longer mention removed signatures.

## 4. AFK: Real URLSession Refresh Retry Regression

- [x] Real `URLSession` path covers 401 -> refresh -> retry.
- [x] Retry sends refreshed Authorization.
- [x] Regression is deterministic and does not hit the network.
- [x] Upload URL validator path policy is shared between GCS and Gemini.

## 5. AFK: Final Verification and Review

- [x] Package tests pass.
- [x] Strict concurrency package tests pass.
- [x] Compile probe passes when `RUN_COMPILE_PROBES=1`.
- [x] App network wiring tests pass or unavailable reason is documented.
- [x] Final review has no open P1/P2/P3 findings.
