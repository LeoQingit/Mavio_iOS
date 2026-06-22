# MavioNetwork Final Review Remediation Plan

## Issue 1: Centralize Path Safety

- Add failing tests proving `MavioPath.dynamic` rejects `%2F`, `%5C`, and decoded encoded separator forms while preserving `.refresh-token`.
- Add an internal `PathSafety` helper.
- Replace local validators in `MavioPath`, `ExternalDestination`, and `NetworkEnvironment`.
- Run targeted endpoint/path tests.

## Issue 2: Make Debug Proxy Explicit and Expose Session Configuration

- Add failing source/API tests proving `makeCustomSession` has no `isDebugMode` parameter, default `NetworkClient.init` exposes `sessionConfiguration`, and app wiring does not auto-wire `environment.isDebug` into proxy trust.
- Remove `isDebugMode` from `makeCustomSession`.
- Simplify `ProxymanDelegate` to explicit DEBUG-only opt-in.
- Thread `SessionConfiguration` through default package/app constructors.
- Update wiring docs.

## Issue 3: Deflake Compile Probes and Document Client Lifetime

- Gate compile subprocess probes behind `RUN_COMPILE_PROBES=1`.
- Add public API documentation for long-lived `NetworkClient` reuse and refresh coordinator sharing.
- Run endpoint model tests and grep for stale symbols.

## Issue 4: Real Session Refresh Retry Regression

- Add a failing real `URLSession` + `URLProtocol` test covering 401 -> refresh -> retry.
- Assert Authorization changes from stale to refreshed token and request body survives retry where applicable.
- Keep existing stub tests as fast unit coverage.

## Final Verification

- Run `swift test --package-path Packages/MavioNetwork`.
- Run strict concurrency package tests.
- Run `xcodebuild` network wiring tests if the simulator is available.
- Run source greps for removed debug proxy symbols and path validator drift.
- Request final spec/code review and close only with no open P1/P2/P3.
