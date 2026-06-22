# Network Production Hardening Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the approved follow-up hardening spec for cache safety, delegate API surface, auth token refresh ownership, conservative retry, header boundaries, app environment construction, response size limits, and maintenance documentation.

**Architecture:** Keep the existing MavioNetwork structure, but tighten behavior at the smallest reliable boundaries: URLSession delegate cache decisions, public API signatures, auth session protocol ownership, replay-safe retry checks, and request preparation. Avoid broad file decomposition in this phase.

**Tech Stack:** Swift, Swift Package Manager, XCTest, Xcode iOS simulator tests.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift` for safe cache presets.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift` for cache marker support, `willCacheResponse`, public delegate API removal, and session tests support.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift` for no-cache markers, cookie request guards, managed Mavio headers, and removal of cache request headers.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift` for retry policy and response body limit configuration.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift` for response-too-large and retry diagnostics if needed.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift` to depend on `AuthSessionRefreshing` and carry retry test dependencies where required.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift` for auth protocol use, transport retry, body size guard, and progress documentation.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift` by replacing it with the new public auth protocol types and internal loading protocol.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift` to depend on internal `AuthSessionRefreshLoading` and document invariants.
- Modify `Mavio/Networking/AppAuthSessionCoordinator.swift` to implement `AuthSessionRefreshing` and internal loading/commit.
- Modify `Mavio/Networking/NetworkClient.swift` for new auth protocol types and app facade compatibility.
- Modify `Mavio/Networking/AppNetworkEnvironmentProvider.swift` for stored environment construction without force unwrap.
- Modify `Mavio/Networking/AppDeviceInfoProvider.swift` only if needed to keep construction semantics consistent.
- Modify tests in `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`, `EndpointPreparationTests.swift`, `EndpointAuthPolicyTests.swift`, `TokenRefreshCoordinatorTests.swift`, `EndpointModelTests.swift`, `NetworkErrorBackendTests.swift`, and `MavioTests/NetworkWiringTests.swift`.

## Task 1: Cache Safety and Cookie Request Guard

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [ ] **Step 1: Write failing tests for optimized presets not using shared disk cache**

In `NetworkPipelineTests`, replace the existing expectation that `.downloadOptimized` uses `URLCache.shared` with a disk-safe assertion:

```swift
func testOptimizedSessionPresetsDoNotUseSharedDiskCache() {
    let presets: [SessionConfiguration] = [
        .aiOptimized,
        .downloadOptimized,
        .uploadOptimized,
        .largeFileUploadOptimized
    ]

    for preset in presets {
        let sessionOwner = URLSessionNetworkSession.makeCustomSession(configuration: preset)
        let configuration = sessionOwner.configuration
        XCTAssertFalse(configuration.urlCache === URLCache.shared)
        XCTAssertEqual(configuration.urlCache?.diskCapacity ?? 0, 0)
    }
}
```

- [ ] **Step 2: Write failing tests for no-store marker and no cache headers**

Add tests in `EndpointPreparationTests`:

```swift
func testMavioAuthenticatedRequestsAreMarkedNonCacheableWithoutCacheControlHeaders() async throws {
    let client = makeClient(authSession: StaticTokenProvider(token: "token"))
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/secure"), auth: .refreshable),
        method: .get,
        responseDecoder: .string()
    )

    let prepared = try await client.prepare(endpoint)

    XCTAssertTrue(URLProtocol.property(forKey: URLSessionNetworkSession.nonCacheableRequestPropertyKey, in: prepared.urlRequest) as? Bool == true)
    XCTAssertNil(prepared.urlRequest.value(forHTTPHeaderField: "Cache-Control"))
    XCTAssertNil(prepared.urlRequest.value(forHTTPHeaderField: "Pragma"))
}

func testExplicitNoStoreRequestsAreMarkedNonCacheableWithoutCacheControlHeaders() async throws {
    let client = makeClient()
    let endpoint = Endpoint<String>(
        destination: .external(try ExternalDestination.https(URL(string: "https://example.com/data")!)),
        method: .get,
        cachePolicy: .noStore,
        responseDecoder: .string()
    )

    let prepared = try await client.prepare(endpoint)

    XCTAssertTrue(URLProtocol.property(forKey: URLSessionNetworkSession.nonCacheableRequestPropertyKey, in: prepared.urlRequest) as? Bool == true)
    XCTAssertNil(prepared.urlRequest.value(forHTTPHeaderField: "Cache-Control"))
    XCTAssertNil(prepared.urlRequest.value(forHTTPHeaderField: "Pragma"))
}

func testMavioRequestsDisableCookieHandlingAtRequestLevel() async throws {
    let client = makeClient(authSession: StaticTokenProvider(token: "token"))
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/secure"), auth: .refreshable),
        method: .get,
        responseDecoder: .string()
    )

    let prepared = try await client.prepare(endpoint)

    XCTAssertEqual(prepared.urlRequest.httpShouldHandleCookies, false)
}
```

- [ ] **Step 3: Write failing cache delegate test**

Add a focused test in `NetworkPipelineTests` that instantiates `SafeRedirectCompositeDelegate` or a test-visible session delegate path and verifies marked requests are not cached. If private access blocks direct delegate calls, use a source-level guard:

```swift
func testURLSessionDelegatePreventsCachingMarkedRequests() throws {
    let source = try packageSource(named: "NetworkSession.swift", folder: "Session")
    XCTAssertTrue(source.contains("willCacheResponse"))
    XCTAssertTrue(source.contains("nonCacheableRequestPropertyKey"))
    XCTAssertTrue(source.contains("completionHandler(nil)"))
}
```

- [ ] **Step 4: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testOptimizedSessionPresetsDoNotUseSharedDiskCache|NetworkPipelineTests/testURLSessionDelegatePreventsCachingMarkedRequests|EndpointPreparationTests/testMavioAuthenticatedRequestsAreMarkedNonCacheableWithoutCacheControlHeaders|EndpointPreparationTests/testExplicitNoStoreRequestsAreMarkedNonCacheableWithoutCacheControlHeaders|EndpointPreparationTests/testMavioRequestsDisableCookieHandlingAtRequestLevel'
```

Expected: fail because presets still use `URLCache.shared`, no marker exists, cache headers still exist, and Mavio request cookies are not request-disabled.

- [ ] **Step 5: Implement disk-safe cache presets**

In `SessionConfiguration.swift`, add a helper and use it for optimized presets:

```swift
private static func memoryOnlyURLCache(memoryCapacity: Int) -> URLCache {
    URLCache(memoryCapacity: memoryCapacity, diskCapacity: 0)
}
```

Use capacities such as:

```swift
urlCache: memoryOnlyURLCache(memoryCapacity: 20 * 1024 * 1024)
```

for optimized presets. Keep `.default` as `urlCache: nil`.

- [ ] **Step 6: Implement internal non-cache marker**

In `NetworkSession.swift`, add:

```swift
public static let nonCacheableRequestPropertyKey = "com.mavio.network.nonCacheable"
```

on `URLSessionNetworkSession`.

In `PreparedRequest.prepare`, after creating the request, set cookies off for both destinations:

```swift
request.httpShouldHandleCookies = false
```

Mark non-cacheable for `.noStore` and authenticated Mavio. Because `URLProtocol.setProperty` mutates an `NSMutableURLRequest`, add a helper that bridges back to `URLRequest`:

```swift
private func markNonCacheable(_ request: inout URLRequest) {
    guard let url = request.url else {
        return
    }
    let mutableRequest = NSMutableURLRequest(
        url: url,
        cachePolicy: request.cachePolicy,
        timeoutInterval: request.timeoutInterval
    )
    mutableRequest.httpMethod = request.httpMethod
    mutableRequest.allHTTPHeaderFields = request.allHTTPHeaderFields
    mutableRequest.httpBody = request.httpBody
    mutableRequest.httpShouldHandleCookies = request.httpShouldHandleCookies
    URLProtocol.setProperty(true, forKey: URLSessionNetworkSession.nonCacheableRequestPropertyKey, in: mutableRequest)
    request = mutableRequest as URLRequest
    request.cachePolicy = .reloadIgnoringLocalCacheData
}
```

Call it from `prepare` after `request.allHTTPHeaderFields` has been assigned, so the bridged request preserves the final header set:

```swift
if shouldPreventURLCacheWrite(for: endpoint) {
    markNonCacheable(&request)
}
```

Implement:

```swift
private func shouldPreventURLCacheWrite<Response: Sendable>(for endpoint: Endpoint<Response>) -> Bool {
    if endpoint.cachePolicy == .noStore {
        return true
    }

    if case .mavio(_, let auth) = endpoint.destination {
        return auth != .none
    }

    return false
}
```

Remove `applyCacheHeaders` and its call sites.

- [ ] **Step 7: Implement willCacheResponse guard**

In `DefaultSafeRedirectDelegate` and `SafeRedirectCompositeDelegate`, add a helper and implement `URLSessionDataDelegate` method:

```swift
private func isNonCacheableRequest(_ request: URLRequest?) -> Bool {
    guard let request else {
        return false
    }
    return URLProtocol.property(forKey: URLSessionNetworkSession.nonCacheableRequestPropertyKey, in: request) as? Bool == true
}

func urlSession(
    _ session: URLSession,
    dataTask: URLSessionDataTask,
    willCacheResponse proposedResponse: CachedURLResponse,
    completionHandler: @escaping @Sendable (CachedURLResponse?) -> Void
) {
    guard !isNonCacheableRequest(dataTask.currentRequest ?? dataTask.originalRequest) else {
        completionHandler(nil)
        return
    }

    completionHandler(proposedResponse)
}
```

In `SafeRedirectCompositeDelegate`, if an explicit delegate implements `willCacheResponse`, let it make the response more restrictive, but never allow caching for marked requests:

```swift
guard !isNonCacheableRequest(dataTask.currentRequest ?? dataTask.originalRequest) else {
    completionHandler(nil)
    return
}
```

- [ ] **Step 8: Remove post-hoc cache removal for no-store**

In `NetworkClient+EndpointPipeline.swift`, remove:

```swift
if prepared.cachePolicy == .noStore {
    await networkSession.removeCachedResponse(for: prepared.urlRequest)
}
```

Leave `NetworkSession.removeCachedResponse` only if still used elsewhere; otherwise keep default method to avoid broader protocol churn in this phase.

- [ ] **Step 9: Run focused tests**

Run the command from Step 4. Expected: pass.

- [ ] **Step 10: Run full package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: pass.

- [ ] **Step 11: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift
git commit -m "fix: prevent authenticated response cache writes"
```

## Task 2: Remove Public Delegate Injection

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing public API guard tests**

Update source-probe tests so package public API may not expose `delegate:`:

```swift
func testCustomSessionPublicAPIDoesNotExposeDelegateInjection() throws {
    let source = try packageSource(named: "NetworkSession.swift", folder: "Session")
    let publicSignatures = source.matches(#"public\s+static\s+func\s+makeCustomSession\s*\([\s\S]*?\)\s*->\s*ManagedURLSession"#)
    XCTAssertTrue(publicSignatures.contains { $0.contains("configuration: SessionConfiguration") })
    XCTAssertFalse(publicSignatures.contains { $0.contains("delegate:") })
}
```

Keep app wiring test that checks `MavioAPIClient.createCustomSession` has no delegate parameter.

- [ ] **Step 2: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testCustomSessionPublicAPIDoesNotExposeDelegateInjection
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testMavioAPIClientDoesNotExposePublicDelegateCustomSessionFactory
```

Expected: package test fails while public delegate API exists.

- [ ] **Step 3: Change API visibility**

In `NetworkSession.swift`, replace:

```swift
public static func makeCustomSession(
    configuration: SessionConfiguration = .default,
    delegate: URLSessionDelegate? = nil
) -> ManagedURLSession
```

with:

```swift
public static func makeCustomSession(
    configuration: SessionConfiguration = .default
) -> ManagedURLSession {
    makeCustomSession(
        configuration: configuration,
        delegate: nil,
        configureURLSessionConfiguration: { _ in }
    )
}
```

Keep the delegate-aware overload internal:

```swift
static func makeCustomSession(
    configuration: SessionConfiguration,
    delegate: URLSessionDelegate?,
    configureURLSessionConfiguration: (URLSessionConfiguration) -> Void
) -> ManagedURLSession
```

Update tests in the same module to call the internal overload where delegate behavior needs coverage.

- [ ] **Step 4: Run focused tests**

Run the Step 2 commands. Expected: pass.

- [ ] **Step 5: Run package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: pass.

- [ ] **Step 6: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift \
        MavioTests/NetworkWiringTests.swift
git commit -m "fix: remove public URLSession delegate injection"
```

## Task 3: Replace AuthSessionCoordinating with AuthSessionRefreshing

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing model/source tests for new protocol**

Update `EndpointModelTests` source probes:

```swift
func testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation() throws {
    let source = try packageSource(named: "AuthSessionCoordinating.swift", folder: "Auth")
    XCTAssertTrue(source.contains("public protocol AuthSessionRefreshing: Sendable"))
    XCTAssertTrue(source.contains("func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken"))
    XCTAssertTrue(source.contains("func handleRefreshFailure() async"))
    XCTAssertTrue(source.contains("public enum AuthTokenRefreshPolicy"))
    XCTAssertTrue(source.contains("case reuseIfValid"))
    XCTAssertTrue(source.contains("case forceRefresh"))
    XCTAssertTrue(source.contains("public enum AuthSessionAccessToken"))
    XCTAssertFalse(source.contains("public protocol AuthSessionCoordinating"))
    XCTAssertFalse(source.contains("func currentAccessToken() async"))
    XCTAssertFalse(source.contains("func isAccessTokenNearlyExpired() async"))
}
```

- [ ] **Step 2: Write failing TOCTOU regression test**

In `EndpointAuthPolicyTests`, create an auth actor that returns `.current` after a first coordinated refresh and counts refresh loader calls. Test concurrent proactive calls do not start a second real refresh after a current token becomes valid:

```swift
func testConcurrentProactiveRefreshReusesCurrentTokenAfterFirstRefreshCompletes() async throws {
    let authSession = GatedRefreshingAuthSession(initialToken: "old", refreshedToken: "new")
    let client = makeClient(authSession: authSession)

    async let first: String = client.refreshTokenIfNeeded()
    await authSession.waitUntilFirstRefreshStarted()
    async let second: String = client.refreshTokenIfNeeded()
    await authSession.releaseRefresh()

    let tokens = try await [first, second]

    XCTAssertEqual(tokens, ["new", "new"])
    XCTAssertEqual(await authSession.refreshLoadCount, 1)
}
```

The helper actor implements `AuthSessionRefreshing` plus internal `AuthSessionRefreshLoading`, with `accessToken(policy:)` checking validity and calling its `TokenRefreshCoordinator` from inside the actor.

- [ ] **Step 3: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests/testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation|EndpointAuthPolicyTests/testConcurrentProactiveRefreshReusesCurrentTokenAfterFirstRefreshCompletes'
```

Expected: fail because old protocol exists and network code still composes token state.

- [ ] **Step 4: Replace protocol definitions**

In `AuthSessionCoordinating.swift`, replace protocol content with:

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

    public var accessToken: String {
        switch self {
        case .current(let token):
            return token
        case .refreshed(let result):
            return result.accessToken
        }
    }
}

protocol AuthSessionRefreshLoading: Sendable {
    func loadRefreshedSession() async throws -> AuthSessionRefreshResult
    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
}
```

Keep `AuthSessionRefreshResult` unchanged.

- [ ] **Step 5: Update TokenRefreshCoordinator**

Change all `any AuthSessionCoordinating` parameters to `any AuthSessionRefreshLoading`.

Make `TokenRefreshCoordinator.refresh(using:)` and `refresh(using:scope:)` internal because their parameter is the internal `AuthSessionRefreshLoading` protocol. Public token access goes through `AuthSessionRefreshing.accessToken(policy:)`.

Add invariant documentation above `TokenRefreshFlight`:

```swift
// Invariants:
// - The lock only protects local waiter/result state; never await while holding it.
// - Continuations are always resumed after releasing the lock.
// - Once commit begins, waiter cancellation must not cancel the commit operation.
// - Completed or cancellation-requested flights must not accept new waiters.
```

- [ ] **Step 6: Update NetworkClient dependencies**

In `NetworkClient.swift`, change:

```swift
let authSession: (any AuthSessionCoordinating)?
```

to:

```swift
let authSession: (any AuthSessionRefreshing)?
```

Update every initializer signature accordingly.

- [ ] **Step 7: Update PreparedRequest token use**

Remove direct `currentAccessToken()` use from `PreparedRequest.headers`. Require the caller to pass the token override for authenticated requests:

```swift
} else {
    token = nil
}
```

In `prepare`, authenticated Mavio requests rely on `authorizationTokenOverride` supplied by pipeline. This prevents request preparation from reaching into auth state.

- [ ] **Step 8: Update pipeline auth flow**

In `refreshTokenIfNeeded()`:

```swift
let token = try await authSession.accessToken(policy: .reuseIfValid)
return token.accessToken
```

In proactive refresh for `.mavio(_, .refreshable)`, fetch the token through the auth session and represent the result as a token-only success:

```swift
case none
case token(String)
case failed(Error)
```

Implementation shape:

```swift
do {
    let token = try await authSession.accessToken(policy: .reuseIfValid)
    return .token(token.accessToken)
} catch {
    if error.isNetworkCancellation {
        throw CancellationError()
    }
    if shouldNotifyRefreshFailure(for: error) {
        try await notifyRefreshFailureIfNeeded(authSession: authSession)
        throw error
    }
    return .failed(error)
}
```

For 401 retry:

```swift
let token = try await authSession.accessToken(policy: .forceRefresh)
```

Use `token.accessToken` as `authorizationTokenOverride`.

Remove pipeline dependence on `TokenRefreshFlightContext` and `TokenRefreshFailureReportGate`; `AuthSessionRefreshing.accessToken(policy:)` owns refresh single-flight details. Add a simple pipeline-local `RefreshFailureNotificationGate` to ensure `handleRefreshFailure()` is called at most once per send operation.

- [ ] **Step 9: Update AppAuthSessionCoordinator**

Implement:

```swift
public actor AppAuthSessionCoordinator: AuthSessionRefreshing, AuthSessionRefreshLoading {
    private let refreshCoordinator = TokenRefreshCoordinator()

    public func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        switch policy {
        case .reuseIfValid:
            if !(await userCore.isTokenNearlyExpired()),
               let token = await userCore.currentToken()?.token,
               !token.isEmpty {
                return .current(token)
            }
        case .forceRefresh:
            break
        }

        let result = try await refreshCoordinator.refresh(using: self)
        return .refreshed(result)
    }
}
```

Use the existing `await userCore.isTokenNearlyExpired()` and `await userCore.currentToken()` calls shown above. Preserve stale commit protection in `commitRefreshedSession(_:)`.

- [ ] **Step 10: Update tests and fakes**

Replace every fake conforming to `AuthSessionCoordinating` with `AuthSessionRefreshing` and, when it is used by `TokenRefreshCoordinatorTests`, also `AuthSessionRefreshLoading`.

Typical fake implementation:

```swift
func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
    if policy == .reuseIfValid, !nearlyExpired, let currentToken {
        return .current(currentToken)
    }

    let result = try await loadRefreshedSession()
    try await commitRefreshedSession(result)
    return .refreshed(result)
}
```

For tests that specifically validate `TokenRefreshCoordinator`, call the coordinator with the fake as `AuthSessionRefreshLoading`.

- [ ] **Step 11: Run focused auth tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests|TokenRefreshCoordinatorTests|EndpointModelTests/testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation'
```

Expected: pass.

- [ ] **Step 12: Run app wiring tests**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: pass.

- [ ] **Step 13: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift \
        Mavio/Networking/AppAuthSessionCoordinator.swift \
        Mavio/Networking/NetworkClient.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift \
        MavioTests/NetworkWiringTests.swift
git commit -m "refactor: centralize auth token refresh policy"
```

## Task 4: Conservative Transport Retry

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Add failing retry model tests**

In `EndpointModelTests`:

```swift
func testEndpointRetryPolicyDefaultsToTransportTransientRetries() {
    let endpoint = Endpoint<String>(
        destination: .mavio(path: MavioCorePath.refreshToken.mavioPath, auth: .none),
        method: .get,
        responseDecoder: .string()
    )

    XCTAssertEqual(endpoint.retryPolicy.maxAttempts, 3)
    XCTAssertTrue(endpoint.retryPolicy.retriesTransportTransientErrors)
    XCTAssertFalse(endpoint.retryPolicy.retriesHTTPStatusCodes)
}
```

- [ ] **Step 2: Add failing behavior tests**

In `NetworkPipelineTests`, add tests:

```swift
func testReplaySafeGETRetriesTransientTransportFailure() async throws {
    let session = SequencedNetworkSession(results: [
        .failure(URLError(.networkConnectionLost)),
        .success(Data("ok".utf8), HTTPURLResponse(url: URL(string: "https://api.mavio.test/value")!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    ])
    let sleeper = RecordingRetrySleeper()
    let client = makeClient(networkSession: session, retrySleeper: sleeper)
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/value"), auth: .none),
        method: .get,
        responseDecoder: .string()
    )

    let value = try await client.send(endpoint)

    XCTAssertEqual(value, "ok")
    XCTAssertEqual(await session.requestCount, 2)
    XCTAssertEqual(await sleeper.sleepCount, 1)
}

func testNonReplaySafePOSTDoesNotRetryTransientTransportFailure() async throws {
    let session = SequencedNetworkSession(results: [
        .failure(URLError(.networkConnectionLost))
    ])
    let client = makeClient(networkSession: session, retrySleeper: RecordingRetrySleeper())
    let endpoint = samplePostBodyEndpoint(auth: .none)

    await XCTAssertThrowsErrorAsync(try await client.send(endpoint))
    XCTAssertEqual(await session.requestCount, 1)
}

func testHTTPTooManyRequestsDoesNotRetryByDefault() async throws {
    let session = SequencedNetworkSession(results: [
        .success(Data(), HTTPURLResponse(url: URL(string: "https://api.mavio.test/value")!, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": "1"])!)
    ])
    let client = makeClient(networkSession: session, retrySleeper: RecordingRetrySleeper())
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/value"), auth: .none),
        method: .get,
        responseDecoder: .string()
    )

    await XCTAssertThrowsErrorAsync(try await client.send(endpoint))
    XCTAssertEqual(await session.requestCount, 1)
}
```

- [ ] **Step 3: Run failing retry tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests/testEndpointRetryPolicyDefaultsToTransportTransientRetries|NetworkPipelineTests/testReplaySafeGETRetriesTransientTransportFailure|NetworkPipelineTests/testNonReplaySafePOSTDoesNotRetryTransientTransportFailure|NetworkPipelineTests/testHTTPTooManyRequestsDoesNotRetryByDefault'
```

Expected: fail because retry policy and sleeper do not exist.

- [ ] **Step 4: Add retry policy types**

In `Endpoint.swift`:

```swift
public struct EndpointRetryPolicy: Sendable, Equatable {
    public let maxAttempts: Int
    public let retriesTransportTransientErrors: Bool
    public let baseDelayMilliseconds: Int
    public let maxDelayMilliseconds: Int

    public static let `default` = EndpointRetryPolicy(
        maxAttempts: 3,
        retriesTransportTransientErrors: true,
        baseDelayMilliseconds: 200,
        maxDelayMilliseconds: 2_000
    )

    public static let disabled = EndpointRetryPolicy(
        maxAttempts: 1,
        retriesTransportTransientErrors: false,
        baseDelayMilliseconds: 0,
        maxDelayMilliseconds: 0
    )

    public var retriesHTTPStatusCodes: Bool { false }
}
```

Add to `Endpoint`:

```swift
public let retryPolicy: EndpointRetryPolicy
```

and initializer parameter:

```swift
retryPolicy: EndpointRetryPolicy = .default
```

- [ ] **Step 5: Add retry sleeper dependency**

Add internal protocol:

```swift
protocol NetworkRetrySleeping: Sendable {
    func sleep(milliseconds: Int) async throws
}

struct TaskNetworkRetrySleeper: NetworkRetrySleeping {
    func sleep(milliseconds: Int) async throws {
        try await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)
    }
}
```

Add `retrySleeper` to `NetworkClient` internal state and initializer defaults. Public initializers default to `TaskNetworkRetrySleeper()`. The test-only initializer accepts a recording sleeper.

- [ ] **Step 6: Implement retry loop**

In `execute`, wrap the `perform` call in a retry loop or add helper:

```swift
func performWithRetry<Response: Sendable>(
    _ prepared: PreparedRequest,
    endpoint: Endpoint<Response>,
    progressRelay: NetworkProgressRelay,
    context: NetworkRequestContext
) async throws -> (Data, HTTPURLResponse, Int)
```

Retry only when:

```swift
endpoint.retryPolicy.retriesTransportTransientErrors
&& allowsReplayAfterRefresh(endpoint)
&& attempt < endpoint.retryPolicy.maxAttempts
&& isTransientTransportError(error)
```

Implement transient matching using `URLError.Code`:

```swift
private func isTransientTransportError(_ error: Error) -> Bool {
    let nsError = error as NSError
    guard nsError.domain == NSURLErrorDomain else {
        return false
    }
    let code = URLError.Code(rawValue: nsError.code)
    return [
        .timedOut,
        .networkConnectionLost,
        .cannotFindHost,
        .cannotConnectToHost,
        .dnsLookupFailed,
        .notConnectedToInternet
    ].contains(code)
}
```

Compute delay:

```swift
let delay = min(
    endpoint.retryPolicy.maxDelayMilliseconds,
    endpoint.retryPolicy.baseDelayMilliseconds * (1 << max(0, attempt - 1))
)
```

No HTTP status retry in this task.

- [ ] **Step 7: Run focused retry tests**

Run the Step 3 command. Expected: pass.

- [ ] **Step 8: Run broader package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests|EndpointAuthPolicyTests|EndpointModelTests'
```

Expected: pass.

- [ ] **Step 9: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
git commit -m "feat: retry replay-safe transient network failures"
```

## Task 5: Header Boundaries and App Environment Construction

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Mavio/Networking/AppNetworkEnvironmentProvider.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing managed header tests**

In `EndpointPreparationTests`:

```swift
func testMavioFrameworkHeadersCannotBeOverriddenByEndpointHeaders() async throws {
    let client = makeClient(deviceInfo: TestDeviceInfo(
        appId: "real-app",
        appVersion: "1.2.3",
        osName: "iOS",
        osVersion: "26.0",
        deviceModel: "iPhone"
    ))
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/headers"), auth: .none),
        method: .get,
        headers: [
            "x-app-id": "spoofed",
            "X-App-Version": "spoofed",
            "X-OS-Name": "spoofed",
            "X-OS-Version": "spoofed",
            "X-Device-Model": "spoofed",
            "X-Client-Time": "spoofed"
        ],
        responseDecoder: .string()
    )

    let request = try await client.prepare(endpoint).urlRequest

    XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Id"), "real-app")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Version"), "1.2.3")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-OS-Name"), "iOS")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-OS-Version"), "26.0")
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-Device-Model"), "iPhone")
    XCTAssertNotEqual(request.value(forHTTPHeaderField: "X-Client-Time"), "spoofed")
}
```

- [ ] **Step 2: Write failing app environment source tests**

In `NetworkWiringTests`:

```swift
func testAppNetworkEnvironmentProviderDoesNotUseForceUnwraps() throws {
    let source = try appSource(named: "AppNetworkEnvironmentProvider.swift", folder: "Networking")
    XCTAssertFalse(source.contains("try!"))
    XCTAssertFalse(source.contains("URL(string: baseURLString)!"))
    XCTAssertTrue(source.contains("public let environment"))
    XCTAssertTrue(source.contains("preconditionFailure"))
}
```

- [ ] **Step 3: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests/testMavioFrameworkHeadersCannotBeOverriddenByEndpointHeaders
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkEnvironmentProviderDoesNotUseForceUnwraps
```

Expected: fail because headers are overrideable and provider uses force unwraps.

- [ ] **Step 4: Update managed headers**

In `PreparedRequest.swift`, add to `mavioManagedHeaderNames`:

```swift
"x-client-time",
"x-app-id",
"x-app-version",
"x-os-name",
"x-os-version",
"x-device-model"
```

- [ ] **Step 5: Update AppNetworkEnvironmentProvider**

Replace computed property with stored `let`:

```swift
public struct AppNetworkEnvironmentProvider: NetworkEnvironmentProviding {
    public static let shared = AppNetworkEnvironmentProvider()

    public let environment: MavioNetwork.NetworkEnvironment

    public init(
        baseURLString: String = Self.defaultBaseURLString,
        isDebug: Bool = Self.defaultIsDebugBuild
    ) {
        guard let baseURL = URL(string: baseURLString) else {
            preconditionFailure("Invalid Mavio API base URL: \(baseURLString)")
        }

        do {
            self.environment = try MavioNetwork.NetworkEnvironment(baseURL: baseURL, isDebug: isDebug)
        } catch {
            preconditionFailure("Invalid Mavio network environment for base URL \(baseURLString): \(error)")
        }
    }

    private static var defaultBaseURLString: String {
        defaultIsDebugBuild ? "https://testing.api.mavio.ai" : "https://api.mavio.ai"
    }

    private static var defaultIsDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}
```

- [ ] **Step 6: Run focused tests**

Run Step 3 commands. Expected: pass.

- [ ] **Step 7: Run app wiring tests**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: pass.

- [ ] **Step 8: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift \
        Mavio/Networking/AppNetworkEnvironmentProvider.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift \
        MavioTests/NetworkWiringTests.swift
git commit -m "fix: protect framework headers and environment setup"
```

## Task 6: Response Size Guard and Progress Documentation

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing model tests**

In `EndpointModelTests`:

```swift
func testEndpointDefaultsToBoundedResponseBodyLimit() {
    let endpoint = Endpoint<String>(
        destination: .mavio(path: MavioCorePath.refreshToken.mavioPath, auth: .none),
        method: .get,
        responseDecoder: .string()
    )

    XCTAssertEqual(endpoint.responseBodyLimit.maxBytes, 10 * 1024 * 1024)
}
```

- [ ] **Step 2: Write failing response-too-large tests**

In `NetworkPipelineTests`:

```swift
func testResponseBodyLimitRejectsOversizedSuccessfulResponseBeforeDecoding() async throws {
    let data = Data(repeating: 1, count: 5)
    let session = StubNetworkSession(data: data, statusCode: 200)
    let client = makeClient(networkSession: session)
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/large"), auth: .none),
        method: .get,
        responseBodyLimit: ResponseBodyLimit(maxBytes: 4),
        responseDecoder: .string()
    )

    await XCTAssertThrowsErrorAsync(try await client.send(endpoint)) { error in
        guard case NetworkError.responseTooLarge(let byteCount, let limit) = error else {
            return XCTFail("Expected responseTooLarge, got \(error)")
        }
        XCTAssertEqual(byteCount, 5)
        XCTAssertEqual(limit, 4)
    }
}

func testUnlimitedResponseBodyLimitAllowsLargeResponse() async throws {
    let data = Data("large".utf8)
    let session = StubNetworkSession(data: data, statusCode: 200)
    let client = makeClient(networkSession: session)
    let endpoint = Endpoint<String>(
        destination: .mavio(path: try MavioPath.dynamic("/large"), auth: .none),
        method: .get,
        responseBodyLimit: .unlimited,
        responseDecoder: .string()
    )

    let value = try await client.send(endpoint)

    XCTAssertEqual(value, "large")
}
```

- [ ] **Step 3: Write failing error diagnostic test**

In `NetworkErrorBackendTests`:

```swift
func testResponseTooLargeDiagnosticDoesNotExposeBody() {
    let error = NetworkError.responseTooLarge(byteCount: 11, limit: 10)

    XCTAssertEqual(error.errorDescription, "Response body exceeded configured limit")
    XCTAssertTrue(error.diagnosticSummary.contains("category=responseTooLarge"))
    XCTAssertTrue(error.diagnosticSummary.contains("byteCount=11"))
    XCTAssertTrue(error.diagnosticSummary.contains("limit=10"))
}
```

- [ ] **Step 4: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests/testEndpointDefaultsToBoundedResponseBodyLimit|NetworkPipelineTests/testResponseBodyLimitRejectsOversizedSuccessfulResponseBeforeDecoding|NetworkPipelineTests/testUnlimitedResponseBodyLimitAllowsLargeResponse|NetworkErrorBackendTests/testResponseTooLargeDiagnosticDoesNotExposeBody'
```

Expected: fail because response limit types and errors do not exist.

- [ ] **Step 5: Add response limit type**

In `Endpoint.swift`:

```swift
public struct ResponseBodyLimit: Sendable, Equatable {
    public let maxBytes: Int?

    public static let `default` = ResponseBodyLimit(maxBytes: 10 * 1024 * 1024)
    public static let unlimited = ResponseBodyLimit(maxBytes: nil)

    public init(maxBytes: Int?) {
        precondition(maxBytes == nil || maxBytes! >= 0, "Response body limit must be non-negative")
        self.maxBytes = maxBytes
    }
}
```

Add to `Endpoint`:

```swift
public let responseBodyLimit: ResponseBodyLimit
```

and initializer parameter:

```swift
responseBodyLimit: ResponseBodyLimit = .default
```

- [ ] **Step 6: Add error case**

In `NetworkError.swift`, add:

```swift
case responseTooLarge(byteCount: Int, limit: Int)
```

Update `errorDescription`, `diagnosticSummary`, and `safeErrorCategory` in pipeline to include this case.

- [ ] **Step 7: Enforce limit after perform before decode/classification**

In `NetworkClient+EndpointPipeline.swift`, after `(data, httpResponse)` returns and before status/decode handling:

```swift
try enforceResponseBodyLimit(endpoint.responseBodyLimit, byteCount: data.count)
```

Helper:

```swift
func enforceResponseBodyLimit(_ limit: ResponseBodyLimit, byteCount: Int) throws {
    guard let maxBytes = limit.maxBytes else {
        return
    }
    guard byteCount <= maxBytes else {
        throw NetworkError.responseTooLarge(byteCount: byteCount, limit: maxBytes)
    }
}
```

This does not prevent `URLSession.data(for:)` allocation, but it prevents oversized responses from flowing into decoding, logging, retries, or retained error bodies.

- [ ] **Step 8: Document progress best-effort semantics**

Add a short comment near `NetworkProgressRelay`:

```swift
// Progress callbacks are best-effort. A successful send return is the completion
// signal; queued callbacks, including a final 1.0, may be dropped after completion
// or cancellation.
```

Do not change progress behavior.

- [ ] **Step 9: Run focused tests**

Run Step 4 command. Expected: pass.

- [ ] **Step 10: Run package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: pass.

- [ ] **Step 11: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift
git commit -m "feat: bound in-memory response bodies"
```

## Task 7: Final Verification and Review

**Files:**
- Review all files changed by Tasks 1-6.

- [ ] **Step 1: Run full Swift package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: pass.

- [ ] **Step 2: Run app network wiring tests**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 3: Run targeted source risk search**

Run:

```bash
rg -n "URLCache\\.shared|Cache-Control|Pragma|public\\s+static\\s+func\\s+makeCustomSession[\\s\\S]*delegate:|AuthSessionCoordinating|currentAccessToken\\(|isAccessTokenNearlyExpired\\(|Retry-After|httpShouldHandleCookies|try!|URL\\(string: baseURLString\\)!|x-app-id|responseTooLarge|responseBodyLimit" Packages/MavioNetwork/Sources Mavio/Networking Packages/MavioNetwork/Tests MavioTests
```

Expected:

- no production `URLCache.shared` in optimized presets;
- no production `Cache-Control` or `Pragma` request-header safety logic;
- no public delegate custom session signature;
- no old public `AuthSessionCoordinating`;
- no network-layer direct `currentAccessToken()` / `isAccessTokenNearlyExpired()`;
- no default `Retry-After` handling;
- Mavio and external request cookie guards covered by tests;
- no force unwrap in `AppNetworkEnvironmentProvider`;
- `x-app-id` appears in managed header tests/list;
- `responseTooLarge` and `responseBodyLimit` appear in code/tests.

- [ ] **Step 4: Dispatch final read-only code review subagent**

Ask the reviewer to inspect all changed files for:

- spec compliance;
- API break correctness;
- cache write bypasses;
- auth refresh race regressions;
- retry unsafe replay;
- response limit edge cases;
- app wiring regressions.

Expected: no blocking findings. Fix any blocking findings before proceeding.

- [ ] **Step 5: Commit final review fixes if any**

If final review required changes, run:

```bash
git status --short
```

Then stage exactly the files changed for the review fix and commit:

```bash
git diff --name-only
git add -u
git commit -m "fix: address hardening followup review"
```

If no fixes were required, do not create an empty commit.

- [ ] **Step 6: Summarize completion**

Report:

- commits created;
- tests run and results;
- accepted residual risks: arbitrary external DNS domains, no default 429/503 retry, no pinning, no large download API, no broad file split.
