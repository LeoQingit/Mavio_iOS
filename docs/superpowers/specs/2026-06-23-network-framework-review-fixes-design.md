# Network Framework Review Fixes Design

## Goal

Fix all findings from the latest MavioNetwork review while preserving the hardened behavior already in place: single-flight token refresh, gated refresh-failure notification, strict cache/auth boundaries, and focused request pipeline responsibilities.

## Scope

This batch covers five confirmed findings:

1. Concurrent shared token refresh followed by replay `401` can notify refresh failure once per replaying request instead of once per refresh flight.
2. `.noRefresh` endpoints can still trigger proactive refresh when the current access token is nearly expired.
3. The package test target does not pass strict concurrency with warnings as errors.
4. `AppDeviceInfoProvider` has two device-info construction semantics.
5. Three pipeline source-shape tests bind tests to private helper names and should be removed.

Out of scope:

- Large file download API.
- `Accept` header changes.
- Default `304` acceptable status behavior.
- Reworking the entire auth retry, transport retry, and logging pipeline object model. That larger refactor remains a later batch.

## Design

### 1. Auth Retry Failure Notification Gate

The retry path currently carries only an authorization token string after a forced refresh. That loses the `TokenRefreshFailureReportGate` attached to the shared refresh flight. When concurrent requests share one refresh and all replay with a `401`, each replay can call `handleRefreshFailure()` directly.

The fix is to introduce an internal/SPI refresh access context that can carry both the authorization token and the refresh failure gate without changing the public `AuthSessionAccessToken.refreshed(AuthSessionRefreshResult)` enum shape.

`CoordinatedAuthSession` will provide the richer context for successful refreshes. `AuthRetryHandler` will return an `AuthRetryDecision.retry` value that contains an `AuthRetryTokenContext`, not a raw `String`. `EndpointPipeline.execute(...)` will pass that context through replay attempts. Terminal replay failures, including replay `401` and terminal response-body-limit failures, will use the gate when reporting refresh failure.

Expected behavior:

- One refresh flight can still be shared by many requests.
- If the replay fails with terminal unauthorized for many requests, `handleRefreshFailure()` is called once for that refresh flight.
- Existing public access-token API shape remains compatible.

### 2. `.noRefresh` Token Policy

`.noRefresh` previously called `.reuseIfValid`. That policy allows refresh when the token is nearly expired, so the endpoint name and behavior diverge.

The compatibility-preserving fix is to keep the public `AuthTokenRefreshPolicy` enum unchanged with only `.reuseIfValid` and `.forceRefresh`, and add an SPI current-token access protocol for implementations that can read the current access token without refreshing. `CoordinatedAuthSession` implements that SPI provider.

`.noRefresh` endpoints use the SPI current-token helper. If the auth session does not opt into SPI current-token access, the fallback returns an empty current token so request preparation omits `Authorization` instead of violating no-refresh semantics.

Expected behavior:

- `.noRefresh` sends the current token if present.
- `.noRefresh` does not call refresh callbacks even when the token is nearly expired.
- `.refreshable` behavior is unchanged.

### 3. Strict Concurrency For Test Target

The production target already passes strict concurrency. The remaining failures are test fixture shape issues:

- static mutable registry state in `TestAuthSessionSupport.swift`;
- locked mutable counters/chunks in delegate test doubles;
- `URLProtocol` test double captured by a `@Sendable` delayed closure.

The fix is to express the actual thread-safety model:

- Move static mutable flight state behind a `final class` registry with internal `NSLock`, stored as `static let`.
- Mark lock-protected test doubles as `@unchecked Sendable` only where needed.
- Keep `NSLock` around cross-queue mutable state.
- Do not use `nonisolated(unsafe)`.

Expected behavior:

- `swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors` passes.
- Runtime behavior of tests remains unchanged.

### 4. App Device Info Single Semantics

`AppDeviceInfoProvider()` and `AppDeviceInfoProvider.live()` currently produce different `osVersion` and `deviceModel` semantics. The app default dependency uses the non-main-actor initializer, leaving `live()` as a drift source.

The fix is to keep one non-main-actor immutable construction path:

- Add or keep a bundle-based initializer for testability.
- Remove `UIDevice.current` usage from this provider.
- Remove `live()` or reduce it to the same construction path if retaining it is necessary for call sites.

Expected behavior:

- App defaults still use `AppDeviceInfoProvider`.
- Device info fields remain immutable stored values.
- There is no second `UIDevice.current` semantics path.

### 5. Remove Three Pipeline Source-Shape Tests

Only these three tests will be removed:

- `testNetworkEventRecorderOwnsLoggingHelpers`
- `testAuthRetryHandlerDoesNotReplayRequestsDirectly`
- `testNetworkClientEndpointPipelineExtensionIsThinDelegationLayer`

Other source-reading tests remain intact when they protect security, public API constraints, crash prevention, or app wiring invariants.

Expected behavior:

- Private helper names no longer block future pipeline refactors.
- Security/API guardrail tests remain in place.

## Testing

Primary verification:

- `swift test --package-path Packages/MavioNetwork`
- `swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors`
- `swift build --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency`
- `xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing`

Focused regression tests:

- Concurrent refresh replay `401` reports refresh failure exactly once.
- `.noRefresh` near-expired token path does not refresh.
- Existing auth retry and transport retry behavior remains green.

## Risks

Adding a public `AuthTokenRefreshPolicy.currentOnly` case would affect exhaustive switches in downstream code, so current-token access remains behind SPI and the public enum stays source compatible.

The refresh context must not expose unsafe mutable state. Only the existing `TokenRefreshFailureReportGate` should cross the retry boundary, and it remains lock protected.
