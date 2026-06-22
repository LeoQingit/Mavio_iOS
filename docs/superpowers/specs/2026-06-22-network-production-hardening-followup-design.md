# Network Production Hardening Follow-up Design

## Goal

Fix the remaining production-risk findings from the second multi-agent network review while preserving the existing MavioNetwork architecture where broad refactors are not required for safety.

## Baseline

`swift test --package-path Packages/MavioNetwork` currently passes with 243 tests, 1 skipped, and 0 failures. The previous test compilation blocker has been fixed before this follow-up begins.

## Decisions

### 1. Cache Safety Is Enforced at the URLSession Cache Boundary

`Cache-Control: no-store` and `Pragma: no-cache` are not treated as local cache safety controls. They may be removed from request construction because they do not hard-prevent iOS `URLCache` writes.

Mavio requests with `auth != .none` and endpoints with explicit `.noStore` must be marked internally as non-cacheable. `URLSessionDataDelegate.urlSession(_:dataTask:willCacheResponse:completionHandler:)` must return `nil` for marked requests so responses never enter `URLCache`.

Optimized session presets must not use `URLCache.shared`. If caching is retained for optimized presets, it must be memory-only with `diskCapacity == 0`; otherwise use `nil`.

Mavio and external requests both set `httpShouldHandleCookies = false` at the request level.

### 2. Public Delegate Injection Is Removed from the Package API

The public package API keeps `URLSessionNetworkSession.makeCustomSession(configuration:)`.

The `delegate:` factory is not public. Internal/test code may still use a delegate-aware factory for redirect and challenge regression coverage, but release package consumers must not be able to inject a trust-all `URLSessionDelegate` through the public API.

### 3. Auth Token Access Is a Single Public Operation

Replace the old public `AuthSessionCoordinating` surface. Network code must not directly compose `currentAccessToken()`, `isAccessTokenNearlyExpired()`, `loadRefreshedSession()`, and `commitRefreshedSession(_:)`.

Public auth API:

```swift
public protocol AuthSessionRefreshing: Sendable {
    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken
    func handleRefreshFailure() async
}

public enum AuthTokenRefreshPolicy: Sendable, Equatable {
    case reuseIfValid
    case forceRefresh
}

public enum AuthSessionAccessToken: Sendable, Equatable {
    case current(String)
    case refreshed(AuthSessionRefreshResult)
}
```

`AuthSessionAccessToken` exposes an `accessToken` convenience property.

Internal refresh loading and commit remains available only through an internal protocol used by `TokenRefreshCoordinator`:

```swift
protocol AuthSessionRefreshLoading: Sendable {
    func loadRefreshedSession() async throws -> AuthSessionRefreshResult
    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
}
```

`NetworkClient.refreshTokenIfNeeded()` and proactive request refresh use `.reuseIfValid`. A 401 replay uses `.forceRefresh`.

### 4. Retry Is Conservative and Transport-Only by Default

Add `EndpointRetryPolicy`. The default policy retries only replay-safe requests when the failure is a transport-level transient error.

Replay-safe means the existing replay policy allows replay: automatic `GET + plain`, or an explicit `.replaySafe`; `.never` must not retry.

Default retry does not handle HTTP 429, HTTP 503, or `Retry-After`. Those require a backend contract and may be added later as explicit opt-in behavior.

Retry tests must not sleep in real time; inject a sleeper/backoff dependency where needed.

### 5. Framework-Owned Mavio Headers Cannot Be Overridden

Endpoint headers cannot override framework-generated Mavio headers:

- `X-Client-Time`
- `X-App-Id`
- `X-App-Version`
- `X-OS-Name`
- `X-OS-Version`
- `X-Device-Model`

Matching is case-insensitive.

No default `Accept` header is added in this phase. Default 304 handling remains unchanged; endpoints needing 304 must opt in with `acceptableStatusCodes` and a decoder that explicitly handles empty-body or not-modified semantics.

### 6. App Environment Construction Fails Fast with Diagnostics

`AppNetworkEnvironmentProvider` constructs a stored `let environment` during initialization. It does not use `try!` or `URL(string:)!`.

Invalid app base URL configuration remains a fail-fast programmer/configuration error, but the failure must include a clear diagnostic message via `preconditionFailure`.

The `NetworkEnvironmentProviding` protocol remains non-throwing.

### 7. Response Size Is Bounded; Download API Is Out of Scope

No download API is added in this phase. The product currently does not need large-file download support.

Add a response body size guard for ordinary in-memory responses. The default limit must prevent accidental OOM from unexpectedly large JSON/error responses, while endpoints can explicitly raise or disable the limit when justified.

`RetainedResponseBody` continues to cap retained error body data separately. The new guard addresses full response allocation and pipeline handling, not only error retention.

### 8. Progress Callbacks Remain Best-Effort

Upload progress callbacks remain best-effort. A successful `send` return is the completion signal. Final progress value `1.0` is not guaranteed to be delivered when callbacks are queued asynchronously.

Do not introduce queue draining or synchronous waiting to guarantee final progress delivery.

### 9. Maintenance Improvements Are Scoped

Add invariant documentation to `TokenRefreshFlight` covering:

- no `await` while holding the lock;
- continuations resume outside the lock;
- post-commit cancellation does not cancel commit;
- completed/cancelled flights do not accept new waiters.

This phase does not split `NetworkClient+EndpointPipeline.swift` or `NetworkSession.swift`. Broad decomposition is deferred until after behavioral hardening.

`AppDeviceInfoProvider` construction semantics should be consistent between production/default and any live helper paths touched by this work. Do not optimize `mavioClientHeaders()` in this phase.

## Verification

Each phase must use TDD: add failing tests first, implement the smallest change, then run focused tests.

Final verification must include:

```bash
swift test --package-path Packages/MavioNetwork
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

If simulator availability changes, use the nearest available iPhone simulator and record the exact destination.

## Out of Scope

- DNS resolution and private-IP rejection for arbitrary external DNS names. The user explicitly accepted default arbitrary DNS domains for now.
- Default HTTP 429/503 retry or `Retry-After` handling.
- Certificate/public-key pinning.
- Large-file download API.
- Broad file decomposition.
