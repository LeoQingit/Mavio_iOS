# Network Review Remediation B Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the second network review remediation batch: sensitive cache reads, external host canonicalization, app refresh staging, public auth fallback safety, upload progress cancellation, and direct test guardrails.

**Architecture:** Keep the existing public API shape. Add small internal helpers at the existing boundaries: request preparation owns cache-read bypass, `ExternalDestination` owns host canonicalization, `AuthRetryHandler` owns public fallback auth failures, `AppAuthSessionCoordinator` owns staged app refresh results, and `UploadProgressReporter` owns cancellation-aware final progress emission.

**Tech Stack:** Swift 5.10, Swift Concurrency, XCTest, URLProtocol-backed integration tests, Xcode iOS Simulator build-for-testing.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
  - Set request cache policy to `.reloadIgnoringLocalCacheData` when the request is sensitive or `.noStore`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
  - Add strict host character validation before existing unsafe host classification.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
  - Make the non-SPI current-token fallback fail with `NetworkError.invalidRequest(reason:)` instead of returning an empty token.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
  - Add public fallback refresh-failure handling for non-SPI `AuthSessionRefreshing`.
- Modify `Mavio/Networking/AppAuthSessionCoordinator.swift`
  - Replace single-slot refresh staging with refresh-ID-keyed staging.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`
  - Add queue-owned cancellation state and `finishIfActive()`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
  - Call `finishIfActive()` after upload transport completion.
- Modify tests:
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
  - `MavioTests/NetworkWiringTests.swift`
- Parent repo must commit the `Packages/MavioNetwork` submodule pointer after package commits.

## Task 1: Sensitive Cache Reads and External Host Canonicalization

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing cache-read bypass tests**

Add URLProtocol-backed tests to `NetworkPipelineTests`.

Test code shape:

```swift
func testAuthenticatedMavioRequestBypassesPreloadedDownloadOptimizedCache() async throws {
    let urlCache = URLCache(memoryCapacity: 512 * 1024, diskCapacity: 0, diskPath: nil)
    defer { urlCache.removeAllCachedResponses() }
    let url = URL(string: "https://api.mavio.test/users/me")!
    let cachedResponse = HTTPURLResponse(
        url: url,
        statusCode: HTTPStatusCode.ok.rawValue,
        httpVersion: nil,
        headerFields: ["Cache-Control": "max-age=3600"]
    )!
    urlCache.storeCachedResponse(
        CachedURLResponse(
            response: cachedResponse,
            data: #"{"value":"cached"}"#.data(using: .utf8)!
        ),
        for: URLRequest(url: url)
    )
    CacheReadBypassURLProtocol.state.reset()
    let sessionOwner = URLSessionNetworkSession.makeCustomSession(
        configuration: .downloadOptimized,
        delegate: nil
    ) { configuration in
        configuration.urlCache = urlCache
        configuration.protocolClasses = [CacheReadBypassURLProtocol.self]
    }
    defer { sessionOwner.invalidateAndCancel() }
    let client = NetworkClient(
        environment: try NetworkEnvironment(baseURL: URL(string: "https://api.mavio.test")!, isDebug: false),
        authSession: StaticCurrentTokenAuthSession(token: "token"),
        deviceInfo: StaticDeviceInfoProvider(appId: "com.mavio.test", appVersion: "1.0", osName: "iOS", osVersion: "26.0", deviceModel: "iPhone"),
        logger: NoopNetworkLogger(),
        managedSession: sessionOwner
    )

    let response = try await client.send(sampleEndpoint(auth: .noRefresh))

    XCTAssertEqual(response, EndpointAuthSampleResponse(value: "network"))
    XCTAssertEqual(CacheReadBypassURLProtocol.state.requestCount, 1)
}
```

Add the same behavior for an external endpoint with `x-goog-api-key`:

```swift
func testExternalSensitiveHeaderRequestBypassesPreloadedDownloadOptimizedCache() async throws {
    let urlCache = URLCache(memoryCapacity: 512 * 1024, diskCapacity: 0, diskPath: nil)
    defer { urlCache.removeAllCachedResponses() }
    let url = URL(string: "https://uploads.example.com/raw")!
    let cachedResponse = HTTPURLResponse(url: url, statusCode: HTTPStatusCode.ok.rawValue, httpVersion: nil, headerFields: ["Cache-Control": "max-age=3600"])!
    urlCache.storeCachedResponse(CachedURLResponse(response: cachedResponse, data: Data("cached".utf8)), for: URLRequest(url: url))
    CacheReadBypassURLProtocol.state.reset()
    let sessionOwner = URLSessionNetworkSession.makeCustomSession(
        configuration: .downloadOptimized,
        delegate: nil
    ) { configuration in
        configuration.urlCache = urlCache
        configuration.protocolClasses = [CacheReadBypassURLProtocol.self]
    }
    defer { sessionOwner.invalidateAndCancel() }
    let client = NetworkClient(environment: try NetworkEnvironment(baseURL: URL(string: "https://api.mavio.test")!, isDebug: false), authSession: nil, deviceInfo: StaticDeviceInfoProvider(appId: "com.mavio.test", appVersion: "1.0", osName: "iOS", osVersion: "26.0", deviceModel: "iPhone"), logger: NoopNetworkLogger(), managedSession: sessionOwner)
    let endpoint = Endpoint<Data>(
        destination: .external(try ExternalDestination.https(url)),
        method: .get,
        headers: ["x-goog-api-key": "api-key"],
        responseDecoder: .rawData
    )

    let data = try await client.send(endpoint)

    XCTAssertEqual(data, Data("network".utf8))
    XCTAssertEqual(CacheReadBypassURLProtocol.state.requestCount, 1)
}
```

Add `CacheReadBypassURLProtocol`, `CacheReadBypassURLProtocolState`, and `StaticCurrentTokenAuthSession` near the existing network test support in the same file. `StaticCurrentTokenAuthSession` must conform to `AuthSessionCurrentAccessTokenProviding` so `.noRefresh` remains a supported path.

- [ ] **Step 2: Write failing external host canonicalization tests**

In `EndpointModelTests`, add:

```swift
func testExternalDestinationRejectsPercentEncodedAuthorityBoundaryHosts() throws {
    let invalidURLs = [
        "https://127.0.0.1%00.evil/upload",
        "https://10.0.0.1%2f.evil/upload",
        "https://10.0.0.1%5c.evil/upload",
        "https://10.0.0.1%40evil.example/upload",
        "https://evil%3f.example/upload",
        "https://evil%23.example/upload",
        "https://evil%20.example/upload",
        "https://evil\t.example/upload"
    ].compactMap(URL.init(string:))

    XCTAssertFalse(invalidURLs.isEmpty)
    for url in invalidURLs {
        XCTAssertThrowsError(try ExternalDestination.https(url), "Expected \(url) to be rejected") { error in
            guard case NetworkError.invalidURL = error else {
                return XCTFail("Expected invalidURL for \(url), got \(error)")
            }
        }
    }
}

func testExternalDestinationRejectsPercentEncodedUnsafeIPAddress() throws {
    let url = try XCTUnwrap(URL(string: "https://%31%32%37.0.0.1/upload"))

    XCTAssertThrowsError(try ExternalDestination.https(url)) { error in
        guard case NetworkError.invalidURL = error else {
            return XCTFail("Expected invalidURL, got \(error)")
        }
    }
}
```

- [ ] **Step 3: Run targeted tests and confirm they fail**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testAuthenticatedMavioRequestBypassesPreloadedDownloadOptimizedCache
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testExternalSensitiveHeaderRequestBypassesPreloadedDownloadOptimizedCache
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testExternalDestinationRejectsPercentEncodedAuthorityBoundaryHosts
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testExternalDestinationRejectsPercentEncodedUnsafeIPAddress
```

Expected before implementation:

- Cache tests return cached values or do not increment URLProtocol request count.
- Host tests allow at least one malformed host.

- [ ] **Step 4: Implement cache-read bypass**

In `EndpointRequestPreparer.markNonCacheableIfNeeded`, mutate the request cache policy before setting the URLProtocol property:

```swift
private func markNonCacheableIfNeeded<Response: Sendable>(
    _ request: URLRequest,
    for endpoint: Endpoint<Response>
) -> URLRequest {
    guard endpoint.cachePolicy == .noStore
        || endpoint.destination.isAuthenticatedMavio
        || containsSensitiveCacheBypassHeader(request) else {
        return request
    }

    guard let mutableRequest = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
        var request = request
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    mutableRequest.cachePolicy = .reloadIgnoringLocalCacheData
    URLProtocol.setProperty(
        true,
        forKey: URLSessionNetworkSession.nonCacheableRequestPropertyKey,
        in: mutableRequest
    )

    return mutableRequest as URLRequest
}
```

- [ ] **Step 5: Implement host validation**

In `NetworkDestination.swift`, add a helper in `ExternalDestinationTrustPolicy` and call it from `ExternalDestination.https(_:)`.

Call site:

```swift
guard ExternalDestinationTrustPolicy.isValidHostSyntax(
    decodedHost: host,
    percentEncodedHost: components.percentEncodedHost
) else {
    throw NetworkError.invalidURL
}
```

Helper:

```swift
static func isValidHostSyntax(decodedHost: String, percentEncodedHost: String?) -> Bool {
    guard !decodedHost.isEmpty,
          let percentEncodedHost,
          !percentEncodedHost.isEmpty,
          !containsForbiddenAuthorityCharacter(decodedHost),
          !containsForbiddenAuthorityCharacter(percentEncodedHost) else {
        return false
    }

    return !percentEncodedHostContainsForbiddenEscape(percentEncodedHost)
}

private static func containsForbiddenAuthorityCharacter(_ value: String) -> Bool {
    value.unicodeScalars.contains { scalar in
        if CharacterSet.controlCharacters.contains(scalar)
            || CharacterSet.whitespacesAndNewlines.contains(scalar) {
            return true
        }

        switch scalar.value {
        case 0x2f, 0x5c, 0x40, 0x3f, 0x23:
            return true
        default:
            return false
        }
    }
}

private static func percentEncodedHostContainsForbiddenEscape(_ host: String) -> Bool {
    var index = host.startIndex
    while index < host.endIndex {
        guard host[index] == "%" else {
            index = host.index(after: index)
            continue
        }

        let first = host.index(after: index)
        guard first < host.endIndex else { return true }
        let second = host.index(after: first)
        guard second < host.endIndex else { return true }
        let hex = String(host[first...second])
        guard let value = UInt8(hex, radix: 16),
              let scalar = UnicodeScalar(Int(value)) else {
            return true
        }
        if containsForbiddenAuthorityCharacter(String(scalar)) {
            return true
        }
        index = host.index(after: second)
    }
    return false
}
```

The helper may stay internal to the private enum.

- [ ] **Step 6: Run targeted tests and commit**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testAuthenticatedMavioRequestBypassesPreloadedDownloadOptimizedCache
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testExternalSensitiveHeaderRequestBypassesPreloadedDownloadOptimizedCache
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testExternalDestinationRejectsPercentEncodedAuthorityBoundaryHosts
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testExternalDestinationRejectsPercentEncodedUnsafeIPAddress
```

Expected: all targeted tests pass.

Commit in the package:

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointRequestPreparer.swift Sources/MavioNetwork/Core/NetworkDestination.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift Tests/MavioNetworkTests/EndpointModelTests.swift
git -C Packages/MavioNetwork commit -m "fix: harden cache and host handling"
```

## Task 2: Auth Fallback and `.noRefresh` Safety

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing `.noRefresh` non-SPI test**

In `EndpointAuthPolicyTests`, add:

```swift
func testNoRefreshWithPlainPublicAuthSessionFailsBeforeSending() async throws {
    let authSession = PlainPublicAuthSession(result: .success(.current("public-token")))
    let session = EndpointAuthStubSession { _ in
        XCTFail("Request must not be sent when .noRefresh cannot obtain current token safely")
        return endpointAuthResponse(status: .ok, data: #"{"value":"sent"}"#.data(using: .utf8)!)
    }
    let client = makeEndpointAuthClient(provider: authSession, session: session)

    do {
        _ = try await client.send(sampleEndpoint(auth: .noRefresh))
        XCTFail("Expected invalidRequest")
    } catch NetworkError.invalidRequest(let reason) {
        XCTAssertTrue(reason.contains("noRefresh"))
    } catch {
        XCTFail("Expected invalidRequest, got \(error)")
    }

    XCTAssertEqual(await session.requestCount(), 0)
}
```

Add `requestCount()` to `EndpointAuthStubSession` if it does not already exist, using the same actor/lock style as its existing captured header helpers.

- [ ] **Step 2: Write failing public fallback refresh failure tests**

Add:

```swift
func testPlainPublicAuthSessionProactiveUnauthorizedNotifiesAndDoesNotSendRequest() async throws {
    let authSession = PlainPublicAuthSession(result: .failure(NetworkError.unauthorized(nil, data: NetworkError.retainedResponseBody(Data()))))
    let session = EndpointAuthStubSession { _ in
        XCTFail("Request must not be sent after proactive refresh unauthorized")
        return endpointAuthResponse(status: .ok, data: #"{"value":"sent"}"#.data(using: .utf8)!)
    }
    let client = makeEndpointAuthClient(provider: authSession, session: session)

    do {
        _ = try await client.send(sampleEndpoint(auth: .refreshable))
        XCTFail("Expected unauthorized")
    } catch NetworkError.unauthorized {
    } catch {
        XCTFail("Expected unauthorized, got \(error)")
    }

    XCTAssertEqual(await authSession.handleRefreshFailureCallCountValue(), 1)
    XCTAssertEqual(await session.requestCount(), 0)
}

func testPlainPublicAuthSessionForceRefreshUnauthorizedNotifiesAndReturnsTerminalUnauthorized() async throws {
    let authSession = PlainPublicAuthSession(results: [
        .success(.current("old-token")),
        .failure(NetworkError.unauthorized(nil, data: NetworkError.retainedResponseBody(Data())))
    ])
    let body = #"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.data(using: .utf8)!
    let session = EndpointAuthStubSession { request in
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer old-token")
        return endpointAuthResponse(status: .unauthorized, data: body)
    }
    let client = makeEndpointAuthClient(provider: authSession, session: session)

    do {
        _ = try await client.send(sampleEndpoint(auth: .refreshable))
        XCTFail("Expected terminal unauthorized")
    } catch NetworkError.unauthorized(let backend, let data) {
        XCTAssertEqual(backend?.msg, "expired")
        XCTAssertEqual(data.data, body)
    } catch {
        XCTFail("Expected unauthorized, got \(error)")
    }

    XCTAssertEqual(await authSession.handleRefreshFailureCallCountValue(), 1)
}
```

Add this support type:

```swift
private actor PlainPublicAuthSession: AuthSessionRefreshing {
    private var results: [Result<AuthSessionAccessToken, Error>]
    private var fallbackResult: Result<AuthSessionAccessToken, Error>
    private var handleRefreshFailureCallCount = 0

    init(result: Result<AuthSessionAccessToken, Error>) {
        self.results = []
        self.fallbackResult = result
    }

    init(results: [Result<AuthSessionAccessToken, Error>]) {
        self.results = results
        self.fallbackResult = .success(.current("fallback-token"))
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        let result = results.isEmpty ? fallbackResult : results.removeFirst()
        switch result {
        case .success(let token):
            return token
        case .failure(let error):
            throw error
        }
    }

    func handleRefreshFailure() async {
        handleRefreshFailureCallCount += 1
    }

    func handleRefreshFailureCallCountValue() -> Int {
        handleRefreshFailureCallCount
    }
}
```

- [ ] **Step 3: Run targeted tests and confirm they fail**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testNoRefreshWithPlainPublicAuthSessionFailsBeforeSending
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testPlainPublicAuthSessionProactiveUnauthorizedNotifiesAndDoesNotSendRequest
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testPlainPublicAuthSessionForceRefreshUnauthorizedNotifiesAndReturnsTerminalUnauthorized
```

Expected before implementation:

- `.noRefresh` test sends a request without `Authorization` or does not throw `invalidRequest`.
- Public fallback tests do not notify `handleRefreshFailure()`.

- [ ] **Step 4: Implement `.noRefresh` unsupported-session failure**

In `AuthSessionCoordinating.swift`, replace the empty-token fallback:

```swift
func currentAccessTokenContextIfAvailable() async throws -> AuthSessionAccessContext {
    if let contextual = self as? any AuthSessionCurrentAccessTokenProviding {
        return try await contextual.currentAccessTokenContext()
    }
    throw NetworkError.invalidRequest(
        reason: "Mavio .noRefresh endpoints require an auth session that can provide the current access token."
    )
}
```

- [ ] **Step 5: Implement public fallback refresh failure handling**

In `AuthRetryHandler`, change the proactive `.reuseIfValid` catch-all so it no longer returns `.none` for refresh failures:

```swift
} catch {
    if error.isNetworkCancellation {
        throw CancellationError()
    }

    if shouldNotifyRefreshFailure(for: error) {
        try await reportRefreshFailureIfNeeded()
    }

    throw error
}
```

Add:

```swift
func reportRefreshFailureIfNeeded() async throws {
    try Task.checkCancellation()
    await authSession?.handleRefreshFailureIfNeeded(for: nil)
}
```

In `retryDecisionAfterUnauthorized`, add a catch-all after the `TokenRefreshFlightError` catch:

```swift
} catch {
    if error.isNetworkCancellation {
        throw CancellationError()
    }
    if shouldNotifyRefreshFailure(for: error) {
        try await reportRefreshFailureIfNeeded()
    }
    return .terminalUnauthorized
}
```

Keep the existing `TokenRefreshFlightError` path unchanged.

- [ ] **Step 6: Keep public API surface guard**

Run the existing public surface test:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation
```

Expected: passes and still asserts `case currentOnly` is absent.

- [ ] **Step 7: Run targeted tests and commit**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testNoRefreshWithPlainPublicAuthSessionFailsBeforeSending
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testPlainPublicAuthSessionProactiveUnauthorizedNotifiesAndDoesNotSendRequest
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testPlainPublicAuthSessionForceRefreshUnauthorizedNotifiesAndReturnsTerminalUnauthorized
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation
```

Expected: all targeted tests pass.

Commit in the package:

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift Sources/MavioNetwork/Core/AuthRetryHandler.swift Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift Tests/MavioNetworkTests/EndpointModelTests.swift
git -C Packages/MavioNetwork commit -m "fix: harden auth fallback handling"
```

## Task 3: App Refresh Staging by Refresh ID

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing app staging tests**

In `NetworkWiringTests`, add:

```swift
func testAppAuthSessionCoordinatorCommitsMatchingStagedRefreshIDsIndependently() async throws {
    let userCore = UserCore.shared
    await userCore.clearSession()
    let first = Token(token: "first-token", expiresAt: Date().addingTimeInterval(3600))
    let second = Token(token: "second-token", expiresAt: Date().addingTimeInterval(3600))
    let loader = QueuedTokenRefreshLoader(tokens: [first, second])
    let coordinator = AppAuthSessionCoordinator(userCore: userCore, refreshTokenLoader: loader.load)

    let firstResult = try await coordinator.loadRefreshedSession()
    let secondResult = try await coordinator.loadRefreshedSession()

    try await coordinator.commitRefreshedSession(firstResult)
    XCTAssertEqual(await userCore.currentToken()?.token, "first-token")
    try await coordinator.commitRefreshedSession(secondResult)
    XCTAssertEqual(await userCore.currentToken()?.token, "second-token")
    await userCore.clearSession()
}

func testAppAuthSessionCoordinatorRejectsStaleRefreshCommitAfterExactEntryWasConsumed() async throws {
    let userCore = UserCore.shared
    await userCore.clearSession()
    let token = Token(token: "token", expiresAt: Date().addingTimeInterval(3600))
    let loader = QueuedTokenRefreshLoader(tokens: [token])
    let coordinator = AppAuthSessionCoordinator(userCore: userCore, refreshTokenLoader: loader.load)
    let result = try await coordinator.loadRefreshedSession()

    try await coordinator.commitRefreshedSession(result)

    await XCTAssertThrowsErrorAsync({
        try await coordinator.commitRefreshedSession(result)
    }) { error in
        XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
    }
    await userCore.clearSession()
}
```

If `XCTAssertThrowsErrorAsync` does not exist, add this local helper to `NetworkWiringTests`:

```swift
private func XCTAssertThrowsErrorAsync<T>(
    _ expression: () async throws -> T,
    _ verify: (Error) -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("Expected error", file: file, line: line)
    } catch {
        verify(error)
    }
}
```

Add:

```swift
private actor QueuedTokenRefreshLoader {
    private var tokens: [Token]

    init(tokens: [Token]) {
        self.tokens = tokens
    }

    func load() async throws -> Token {
        guard !tokens.isEmpty else {
            throw NetworkError.invalidRequest(reason: "No queued token")
        }
        return tokens.removeFirst()
    }
}
```

- [ ] **Step 2: Run targeted tests and confirm first test fails**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected before implementation: compile passes, but if running the specific simulator test is available, `testAppAuthSessionCoordinatorCommitsMatchingStagedRefreshIDsIndependently` fails because the first commit sees the second token as the most recent staged session.

- [ ] **Step 3: Implement refresh-ID-keyed staging**

In `AppAuthSessionCoordinator.swift`, replace:

```swift
private var mostRecentLoadedSession: (refreshID: UInt64, token: Token)?
```

with:

```swift
private var stagedLoadedSessions: [UInt64: Token] = [:]
```

Change `loadRefreshedSession()` and `commitRefreshedSession(_:)` from `private` to internal methods. They are already app-internal implementation hooks, and `NetworkWiringTests` must exercise exact staged-result behavior through `@testable import Mavio`.

Change `loadRefreshedSession()` to:

```swift
func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
    try Task.checkCancellation()
    let token = try await refreshTokenLoader()
    try Task.checkCancellation()
    nextRefreshID &+= 1
    let refreshID = nextRefreshID
    stagedLoadedSessions[refreshID] = token
    return AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)
}
```

Change `commitRefreshedSession(_:)` to:

```swift
func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
    try Task.checkCancellation()

    guard let refreshID = result.refreshID,
          let token = stagedLoadedSessions.removeValue(forKey: refreshID) else {
        throw AppAuthSessionCoordinatorError.staleRefreshCommit
    }

    await userCore.update(token: token)
}
```

- [ ] **Step 4: Run app build/test command and commit**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: `TEST BUILD SUCCEEDED`.

Commit in the parent repo:

```bash
git add Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift
git commit -m "fix: stage app auth refreshes by id"
```

## Task 4: Upload Progress Cancellation

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing reporter-level cancellation test**

In `NetworkPipelineTests`, add:

```swift
func testUploadProgressReporterDoesNotFinishAfterCancel() {
    let recorder = ProgressRecorder()
    let reporter = UploadProgressReporter(
        expectedBytes: 100,
        progressHandler: { recorder.append($0) }
    )

    reporter.report(totalBytesSent: 50, totalBytesExpectedToSend: 100)
    reporter.cancel()
    reporter.finishIfActive()

    XCTAssertEqual(recorder.values, [0.5])
}
```

Before implementation this will not compile because `finishIfActive()` does not exist.

- [ ] **Step 2: Rewrite the source-shape cancellation test**

Remove `testURLSessionUploadWithProgressChecksCancellationBeforeFinishingProgress`. Replace it with a source-shape guard that only checks the production call site no longer uses raw `finish()`:

```swift
func testURLSessionUploadUsesCancellationAwareProgressFinish() throws {
    let source = try networkSessionSource()

    XCTAssertTrue(source.contains("reporter?.finishIfActive()"))
    XCTAssertFalse(source.contains("reporter?.finish()"))
}
```

This guard is narrow and directly tied to the newly introduced safety API.

- [ ] **Step 3: Run targeted tests and confirm failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadProgressReporterDoesNotFinishAfterCancel
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadUsesCancellationAwareProgressFinish
```

Expected before implementation: compile fails or tests fail because `finishIfActive()` is absent and `NetworkSession` still calls `finish()`.

- [ ] **Step 4: Implement cancellation-aware finish**

In `UploadProgressReporter.swift`, add `isCancelled` and replace finish behavior:

```swift
private var isCancelled = false

func finish() {
    emit(1)
}

func finishIfActive() {
    emit(1, requiresActive: true)
}

func cancel() {
    if DispatchQueue.getSpecific(key: callbackQueueKey) == true {
        isCancelled = true
        progressHandler = nil
    } else {
        callbackQueue.sync {
            isCancelled = true
            progressHandler = nil
        }
    }
}

private func emit(_ value: Double, requiresActive: Bool = false) {
    guard value.isFinite else {
        return
    }

    let clampedValue = min(1, max(0, value))
    if DispatchQueue.getSpecific(key: callbackQueueKey) == true {
        emitOnCallbackQueue(clampedValue, requiresActive: requiresActive)
    } else {
        callbackQueue.sync {
            emitOnCallbackQueue(clampedValue, requiresActive: requiresActive)
        }
    }
}

private func emitOnCallbackQueue(_ clampedValue: Double, requiresActive: Bool) {
    if requiresActive, isCancelled {
        return
    }
    if let lastValue {
        guard clampedValue > lastValue else {
            return
        }
    }

    lastValue = clampedValue
    progressHandler?(clampedValue)
}
```

Keep `finish()` for existing reporter unit tests. It can still emit unconditionally for direct reporter semantics; production upload will use `finishIfActive()`.

In `NetworkSession.swift`, change:

```swift
reporter?.finish()
```

to:

```swift
reporter?.finishIfActive()
```

- [ ] **Step 5: Run targeted upload tests and commit**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadProgressReporterDoesNotFinishAfterCancel
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadUsesCancellationAwareProgressFinish
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadCancellationAfterResponseBodyBeforeCompletionDoesNotEmitFinalProgress
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadProgressReporterSerializesAndKeepsProgressMonotonic
```

Expected: all targeted tests pass.

Commit in the package:

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/UploadProgressReporter.swift Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: make upload progress finish cancellation-aware"
```

## Task 5: Integration, Submodule Pointer, and Full Verification

**Files:**
- Modify: `Packages/MavioNetwork` submodule pointer in parent repo
- Review: `docs/superpowers/specs/2026-06-23-network-review-remediation-b-design.md`

- [ ] **Step 1: Run package full tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all package tests pass.

- [ ] **Step 2: Run strict concurrency package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors
```

Expected: all package tests pass with warnings treated as errors.

- [ ] **Step 3: Run strict concurrency package build**

Run:

```bash
swift build --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency
```

Expected: build succeeds.

- [ ] **Step 4: Run parent app build-for-testing**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: `TEST BUILD SUCCEEDED`.

- [ ] **Step 5: Run diff checks**

Run:

```bash
git diff --check
git -C Packages/MavioNetwork diff --check
```

Expected: no output and exit code 0.

- [ ] **Step 6: Commit parent submodule pointer**

Run:

```bash
git status --short
git -C Packages/MavioNetwork status --short
git add Packages/MavioNetwork
git commit -m "chore: integrate network review remediation b"
```

Expected:

- Package working tree is clean.
- Parent repo records the new package commit through the `Packages/MavioNetwork` submodule pointer.

- [ ] **Step 7: Final status check**

Run:

```bash
git status --short
git -C Packages/MavioNetwork status --short
```

Expected: both commands print no tracked or untracked changes from this batch.

## Review Requirements

After each implementation task:

1. Dispatch a spec-compliance reviewer with the task requirements and changed files.
2. Fix every Critical or Important issue.
3. Dispatch a code-quality reviewer.
4. Fix every Critical or Important issue.
5. Only then proceed to the next task.

Final review must cover the whole range from parent commit `00b8a32` to the final parent HEAD and the package range from `27aac8e` to the final package HEAD.
