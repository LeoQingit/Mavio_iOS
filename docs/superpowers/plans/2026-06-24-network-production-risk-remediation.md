# Network Production Risk Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the approved production risks from the strict network framework review while preserving the user-approved API boundaries.

**Architecture:** Apply focused changes to the existing MavioNetwork pipeline, session, auth, destination, and upload-option seams. Each task starts with failing regression tests, implements the minimum production change, and verifies the affected test slice before committing.

**Tech Stack:** Swift Package Manager, XCTest, `URLSession`, actors, `NetworkClient`, `Endpoint`, `ManagedURLSession`.

---

## File Structure

- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
  - Owns `ManagedURLSession` lifecycle and upload file preflight validation in the URLSession-backed transport.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`
  - Owns streaming body collection and early completion when auth diagnostic caps are reached.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
  - Carries URLProtocol markers for response body handling.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
  - Wires auth diagnostic cap markers, validates required auth tokens, and passes transport retry policy to retry decisions.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
  - Adds endpoint-level transport retry policy while keeping auth replay policy separate.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointReplayRules.swift`
  - Keeps auth replay rules and adds automatic transport retry eligibility helper.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
  - Uses the new endpoint transport retry policy rather than auth replay policy.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
  - Fails fast for authenticated Mavio endpoints when no auth session exists.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
  - Strips external `Authorization` headers by default.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
  - Extends IPv6 literal denylist.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift`
  - Adds expected file size to `UploadOptions`.
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
  - Sets expected file size in upload options for file-backed direct upload endpoints.
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

---

### Task 1: Managed Session Invalidation Upgrade

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift:41-83`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift:652-725`

- [ ] **Step 1: Write failing lifecycle tests**

Replace `testManagedURLSessionDeinitDoesNotCancelAfterFinishTasksAndInvalidate` with two tests:

```swift
@available(macOS, deprecated: 10.15)
func testManagedURLSessionInvalidateAndCancelUpgradesAfterFinishTasksAndInvalidate() {
    let urlSession = RecordingURLSession()
    let sessionOwner = ManagedURLSession(urlSession: urlSession)

    sessionOwner.finishTasksAndInvalidate()
    sessionOwner.invalidateAndCancel()
    sessionOwner.invalidateAndCancel()

    XCTAssertEqual(urlSession.finishTasksAndInvalidateCallCount, 1)
    XCTAssertEqual(urlSession.invalidateAndCancelCallCount, 1)
}

@available(macOS, deprecated: 10.15)
func testManagedURLSessionDeinitCancelsAfterOnlyFinishTasksAndInvalidate() {
    let urlSession = RecordingURLSession()

    autoreleasepool {
        var sessionOwner: ManagedURLSession? = ManagedURLSession(urlSession: urlSession)
        sessionOwner?.finishTasksAndInvalidate()
        sessionOwner = nil
    }

    XCTAssertEqual(urlSession.finishTasksAndInvalidateCallCount, 1)
    XCTAssertEqual(urlSession.invalidateAndCancelCallCount, 1)
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testManagedURLSessionInvalidateAndCancelUpgradesAfterFinishTasksAndInvalidate|NetworkPipelineTests/testManagedURLSessionDeinitCancelsAfterOnlyFinishTasksAndInvalidate'
```

Expected: both new tests fail because `invalidateAndCancel()` is currently a no-op after `finishTasksAndInvalidate()` and `deinit` does not cancel a finishing session.

- [ ] **Step 3: Implement minimal lifecycle state**

In `ManagedURLSession`, replace the single boolean with a state enum:

```swift
private enum InvalidationState {
    case active
    case finishing
    case cancelled
}

private let invalidationLock = NSLock()
private var invalidationState: InvalidationState = .active
```

Update lifecycle methods:

```swift
deinit {
    if markCancelledIfNeeded() {
        urlSession.invalidateAndCancel()
    }
}

public func invalidateAndCancel() {
    if markCancelledIfNeeded() {
        urlSession.invalidateAndCancel()
    }
}

public func finishTasksAndInvalidate() {
    if markFinishingIfNeeded() {
        urlSession.finishTasksAndInvalidate()
    }
}

private func markFinishingIfNeeded() -> Bool {
    invalidationLock.withLock {
        guard invalidationState == .active else {
            return false
        }

        invalidationState = .finishing
        return true
    }
}

private func markCancelledIfNeeded() -> Bool {
    invalidationLock.withLock {
        guard invalidationState != .cancelled else {
            return false
        }

        invalidationState = .cancelled
        return true
    }
}
```

- [ ] **Step 4: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testManagedURLSessionInvalidatesOnDeinit|NetworkPipelineTests/testManagedURLSessionReleaseAfterFinishTasksAndInvalidateDoesNotCancelInFlightTask|NetworkPipelineTests/testManagedURLSessionInvalidateAndCancelUpgradesAfterFinishTasksAndInvalidate|NetworkPipelineTests/testManagedURLSessionDeinitCancelsAfterOnlyFinishTasksAndInvalidate'
```

Expected: all selected tests pass. If `testManagedURLSessionReleaseAfterFinishTasksAndInvalidateDoesNotCancelInFlightTask` fails because deinit now cancels the real in-flight task, update that test name/expectation only if product behavior requires deinit to force-cancel finishing sessions as specified.

- [ ] **Step 5: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "fix: allow managed session cancel escalation"
```

---

### Task 2: Auth 401 Diagnostic Body Cap

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [ ] **Step 1: Write failing managed-session regression test**

Add this test near existing real URLSession auth tests:

```swift
func testRefreshableEndpointInitialManagedURLSessionUnauthorizedStopsAtDiagnosticCapAndStillRefreshes() async throws {
    RealRefreshRetryURLProtocol.state.reset()
    let observedBodySize = NetworkError.maxRetainedBodyBytes + 4096
    RealRefreshRetryURLProtocol.state.configureStaleTokenResponse(
        payload: String(repeating: "x", count: observedBodySize),
        sendsContentLength: false,
        chunkSize: 4096
    )
    let provider = EndpointTokenProviderSpy(
        initialToken: "stale-token",
        refreshResult: .failure(NetworkError.unauthorized(nil, data: Data()))
    )
    let logger = CapturingEndpointAuthLogger()
    let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
        configuration.protocolClasses = [RealRefreshRetryURLProtocol.self]
    }
    defer { managedSession.invalidateAndCancel() }
    let client = NetworkClient(
        environment: try! NetworkEnvironment(baseURL: URL(string: "https://api.mavio.test")!, isDebug: false),
        authSession: provider,
        deviceInfo: StaticDeviceInfoProvider(
            appId: "com.mavio.test",
            appVersion: "1.0",
            osName: "iOS",
            osVersion: "17.0",
            deviceModel: "iPhone"
        ),
        logger: logger,
        networkSession: URLSessionNetworkSession(managedSession: managedSession)
    )
    let endpoint = Endpoint<EndpointAuthSampleResponse>(
        destination: .mavio(path: try MavioPath.dynamic("/real-session/initial-unauthorized"), auth: .refreshable),
        method: .get,
        replayPolicy: .replaySafe,
        responseBodyLimit: .bytes(observedBodySize + 1024),
        responseDecoder: .json()
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected terminal unauthorized")
    } catch NetworkError.unauthorized(_, let data) {
        XCTAssertEqual(data.count, NetworkError.maxRetainedBodyBytes)
        XCTAssertTrue(data.isTruncated)
        XCTAssertLessThan(data.originalByteCount, observedBodySize)
    } catch {
        XCTFail("Expected unauthorized, got \(error)")
    }

    XCTAssertEqual(await provider.refreshCallCountValue(), 3)
    XCTAssertEqual(await provider.onRefreshFailedCallCountValue(), 1)
    XCTAssertEqual(RealRefreshRetryURLProtocol.state.snapshot().authorizationHeaders, ["Bearer stale-token"])
    XCTAssertEqual(logger.events.filter { $0.kind == .failure }.map(\.attempt), [1])
}
```

Add a second managed-session test for terminal retry 401 over limit if no equivalent managed test exists:

```swift
func testRefreshableEndpointManagedSessionRetryUnauthorizedBodyLimitThrowsResponseTooLargeAndNotifiesOnce() async throws {
    try await assertRefreshableEndpoint401RefreshRetryUsesRealURLSessionAndReplaysBodyWhenRetryUnauthorizedBodyLimitThrowsResponseTooLarge(
        usesManagedSession: true
    )
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/testRefreshableEndpointInitialManagedURLSessionUnauthorizedStopsAtDiagnosticCapAndStillRefreshes|EndpointAuthPolicyTests/testRefreshableEndpointManagedSessionRetryUnauthorizedBodyLimitThrowsResponseTooLargeAndNotifiesOnce'
```

Expected: first test fails because the initial 401 reads the full body; second may fail if no helper overload exists for managed retry terminal 401. Add the helper overload in the test file before implementing production code.

- [ ] **Step 3: Add diagnostic cap request marker**

In `URLSessionNetworkSession`, add:

```swift
static let diagnosticResponseBodyLimitStatusCodesRequestPropertyKey = "com.mavio.network.diagnosticResponseBodyLimitStatusCodes"
```

In `PreparedRequest`, add:

```swift
func markingDiagnosticResponseBodyLimitStatusCodes(_ statusCodes: Set<Int>) -> PreparedRequest {
    guard !statusCodes.isEmpty,
          let mutableRequest = (urlRequest as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
        return self
    }

    URLProtocol.setProperty(
        Array(statusCodes),
        forKey: URLSessionNetworkSession.diagnosticResponseBodyLimitStatusCodesRequestPropertyKey,
        in: mutableRequest
    )

    return PreparedRequest(
        urlRequest: mutableRequest as URLRequest,
        destination: destination,
        task: task,
        cachePolicy: cachePolicy,
        responseBodyLimit: responseBodyLimit
    )
}
```

In `EndpointPipeline.prepare` chaining, add `.markingDiagnosticResponseBodyLimitStatusCodes(...)` for initial refreshable 401 only.

- [ ] **Step 4: Add collector early success for diagnostic cap**

Extend `ResponseBodyLimitCollector` with a `diagnosticBodyLimitStatusCodes` set and `isDiagnosticCappedStatus` flag. In the exempt-status receive branch, after retaining bytes and confirming `response` exists:

```swift
if isDiagnosticCappedStatus,
   observedByteCount > NetworkError.maxRetainedBodyBytes {
    return .success((
        CollectedHTTPBody(
            retainedData: data,
            observedByteCount: observedByteCount
        ),
        response
    ))
}
```

The router already cancels the task and completes the collector when `receive(data:)` returns a terminal result.

Mirror the behavior in `collectRawSessionDataResponse`: when an exempt diagnostic-capped status exceeds `NetworkError.maxRetainedBodyBytes`, return the current `CollectedHTTPBody` and response instead of continuing to read the stream.

- [ ] **Step 5: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/testRefreshableEndpointInitialManagedURLSessionUnauthorizedStopsAtDiagnosticCapAndStillRefreshes|EndpointAuthPolicyTests/testRefreshableEndpointInitialManagedURLSessionUnauthorizedRetainsObservedBodyMetadataAfterRefreshFailure|EndpointAuthPolicyTests/testRefreshableEndpointManagedSessionRetryUnauthorizedBodyLimitThrowsResponseTooLargeAndNotifiesOnce'
```

Expected: selected tests pass. Update old tests that asserted full initial 401 observed byte count so they now assert capped/truncated initial diagnostic metadata.

- [ ] **Step 6: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
git commit -m "fix: cap initial auth diagnostic bodies"
```

---

### Task 3: Auth Replay vs Transport Retry Split

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointReplayRules.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [ ] **Step 1: Write failing model and retry tests**

Add to `EndpointModelTests`:

```swift
func testEndpointDefaultsToAutomaticTransportRetryPolicy() {
    let endpoint = Endpoint<Data>(
        destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .none),
        method: .get,
        responseDecoder: .rawData
    )

    XCTAssertEqual(endpoint.transportRetryPolicy, .automatic)
}
```

Add to `NetworkPipelineTests` near transport retry tests:

```swift
func testReplaySafePostDoesNotTransportRetryByDefault() async throws {
    let session = ScriptedNetworkSession(
        outcomes: [
            .failure(URLError(.networkConnectionLost)),
            .success(response(status: .ok, data: Data("duplicated".utf8)))
        ]
    )
    let sleeper = RecordingRetrySleeper()
    let client = makeClient(session: session, retrySleeper: { @Sendable duration in
        try await sleeper.sleep(for: duration)
    })
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .post,
        task: .body(.data(Data("payload".utf8))),
        replayPolicy: .replaySafe,
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected networkConnectionLost")
    } catch NetworkError.requestFailed(let error as URLError) {
        XCTAssertEqual(error.code, .networkConnectionLost)
    } catch {
        XCTFail("Expected networkConnectionLost requestFailed, got \(error)")
    }

    XCTAssertEqual(await session.requestCount(), 1)
    XCTAssertEqual(await sleeper.sleepCount(), 0)
}

func testExplicitTransportRetryAllowsReplaySafePostTransientRetry() async throws {
    let session = ScriptedNetworkSession(
        outcomes: [
            .failure(URLError(.networkConnectionLost)),
            .success(response(status: .ok, data: Data("recovered".utf8)))
        ]
    )
    let sleeper = RecordingRetrySleeper()
    let client = makeClient(session: session, retrySleeper: { @Sendable duration in
        try await sleeper.sleep(for: duration)
    })
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .post,
        task: .body(.data(Data("payload".utf8))),
        replayPolicy: .replaySafe,
        transportRetryPolicy: .retryTransientFailures,
        responseDecoder: .rawData
    )

    let data = try await client.send(endpoint)

    XCTAssertEqual(data, Data("recovered".utf8))
    XCTAssertEqual(await session.requestCount(), 2)
    XCTAssertEqual(await sleeper.sleepCount(), 1)
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests/testEndpointDefaultsToAutomaticTransportRetryPolicy|NetworkPipelineTests/testReplaySafePostDoesNotTransportRetryByDefault|NetworkPipelineTests/testExplicitTransportRetryAllowsReplaySafePostTransientRetry'
```

Expected: model test does not compile until policy exists; retry test currently retries `.replaySafe` POST because retry policy uses auth replay rules.

- [ ] **Step 3: Add endpoint transport retry API**

In `Endpoint.swift`, add:

```swift
public enum EndpointTransportRetryPolicy: Sendable, Equatable {
    case automatic
    case retryTransientFailures
    case disabled
}
```

Add a stored property to `Endpoint`:

```swift
public let transportRetryPolicy: EndpointTransportRetryPolicy
```

Add an initializer parameter with default:

```swift
transportRetryPolicy: EndpointTransportRetryPolicy = .automatic,
```

Set `self.transportRetryPolicy = transportRetryPolicy`.

- [ ] **Step 4: Split retry eligibility**

In `EndpointReplayRules.swift`, keep `allowsReplay` unchanged for auth replay and add:

```swift
static func allowsAutomaticTransportRetry<Response: Sendable>(_ endpoint: Endpoint<Response>) -> Bool {
    guard endpoint.method == .get else {
        return false
    }

    if case .plain = endpoint.task {
        return true
    }

    return false
}
```

In `TransportRetryPolicy.decision`, replace `EndpointReplayRules.allowsReplay(endpoint)` with:

```swift
guard attempt < 3,
      allowsTransportRetry(endpoint),
      let underlying = requestFailureUnderlyingError(error),
      isTransientTransportFailure(underlying) else {
    return .doNotRetry
}
```

and add:

```swift
private func allowsTransportRetry<Response: Sendable>(_ endpoint: Endpoint<Response>) -> Bool {
    switch endpoint.transportRetryPolicy {
    case .automatic:
        return EndpointReplayRules.allowsAutomaticTransportRetry(endpoint)
    case .retryTransientFailures:
        return true
    case .disabled:
        return false
    }
}
```

- [ ] **Step 5: Update existing tests for new semantics**

Update any existing test that says `.replaySafe` controls transport retry to either:

- use GET/plain with default automatic retry, or
- pass `transportRetryPolicy: .retryTransientFailures` when testing explicit retry.

Do not change auth 401 replay tests except for compile fixes adding the default parameter where needed.

- [ ] **Step 6: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests/testEndpointDefaultsToAutomaticTransportRetryPolicy|NetworkPipelineTests/testReplaySafeGetRetriesTransientTimeoutAndUsesInjectedSleeper|NetworkPipelineTests/testReplaySafePostDoesNotTransportRetryByDefault|NetworkPipelineTests/testExplicitTransportRetryAllowsReplaySafePostTransientRetry|EndpointAuthPolicyTests/testReplaySafePostBodyRetryUnauthorizedNotifiesOnceAndSurfacesRetryBody'
```

Expected: selected tests pass.

- [ ] **Step 7: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointReplayRules.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
git commit -m "fix: split auth replay from transport retry"
```

---

### Task 4: Auth Fail-Fast and External Authorization Stripping

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing auth fail-fast tests**

Add to `EndpointAuthPolicyTests`:

```swift
func testRefreshableEndpointWithoutAuthSessionFailsBeforeSending() async throws {
    let session = EndpointAuthStubSession { _ in
        XCTFail("Authenticated request without auth session must not be sent")
        return endpointAuthResponse(status: .ok, data: Data())
    }
    let client = makeEndpointAuthClient(provider: nil, session: session)

    do {
        _ = try await client.send(sampleEndpoint(auth: .refreshable))
        XCTFail("Expected invalidRequest")
    } catch NetworkError.invalidRequest(let reason) {
        XCTAssertTrue(reason.contains("auth session"))
    } catch {
        XCTFail("Expected invalidRequest, got \(error)")
    }

    XCTAssertEqual(await session.authorizationHeaders(), [])
}

func testNoRefreshEndpointWithEmptyTokenFailsBeforeSending() async throws {
    let provider = EndpointTokenProviderSpy(initialToken: "", refreshResult: .success("unused"), isTokenNearlyExpired: false)
    let session = EndpointAuthStubSession { _ in
        XCTFail("Authenticated request with empty token must not be sent")
        return endpointAuthResponse(status: .ok, data: Data())
    }
    let client = makeEndpointAuthClient(provider: provider, session: session)

    do {
        _ = try await client.send(sampleEndpoint(auth: .noRefresh))
        XCTFail("Expected invalidRequest")
    } catch NetworkError.invalidRequest(let reason) {
        XCTAssertTrue(reason.contains("token"))
    } catch {
        XCTFail("Expected invalidRequest, got \(error)")
    }

    XCTAssertEqual(await session.authorizationHeaders(), [])
}
```

If `makeEndpointAuthClient(provider: nil, session:)` does not exist, add a local overload that passes `authSession: nil`.

- [ ] **Step 2: Write failing external Authorization test updates**

In `EndpointPreparationTests`, replace `testExternalEndpointKeepsExplicitAuthorizationHeader` with:

```swift
func testExternalEndpointStripsExplicitAuthorizationHeader() async throws {
    let client = makeClient(token: "secret-token")
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .get,
        headers: [
            "Authorization": "Bearer third-party-token",
            "X-Goog-Api-Key": "gemini-secret"
        ],
        responseDecoder: .rawData
    )

    let request = try await client.prepare(endpoint).urlRequest

    XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    XCTAssertEqual(request.value(forHTTPHeaderField: "X-Goog-Api-Key"), "gemini-secret")
    XCTAssertEqual(nonCacheableMarker(in: request), true)
}
```

Update `testExternalSensitiveIdentityHeadersMarkFinalRequestNonCacheable` so the `Authorization` cases assert stripped header and no marker from that header, while API key cases still assert marker.

- [ ] **Step 3: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/testRefreshableEndpointWithoutAuthSessionFailsBeforeSending|EndpointAuthPolicyTests/testNoRefreshEndpointWithEmptyTokenFailsBeforeSending|EndpointPreparationTests/testExternalEndpointStripsExplicitAuthorizationHeader|EndpointPreparationTests/testExternalSensitiveIdentityHeadersMarkFinalRequestNonCacheable'
```

Expected: auth tests fail because requests are currently sent without token; external test fails because `Authorization` is currently kept.

- [ ] **Step 4: Implement auth fail-fast**

In `AuthRetryHandler.refreshTokenBestEffortIfNeeded`, when `destination` is `.mavio(_, auth)` and `auth != .none`, throw if `authSession == nil`:

```swift
guard let authSession else {
    if case .mavio(_, let auth) = destination, auth != .none {
        throw NetworkError.invalidRequest(reason: "Authenticated Mavio endpoints require an auth session.")
    }
    return .none
}
```

In `EndpointPipeline.execute`, after computing the selected token and before `requestPreparer.prepare`, validate:

```swift
let authorizationToken = authorizationTokenOverride?.authorizationToken ?? refreshedToken
try validateRequiredAuthorizationToken(for: endpoint.destination, token: authorizationToken)
```

Add:

```swift
private func validateRequiredAuthorizationToken(
    for destination: NetworkDestination,
    token: String?
) throws {
    guard case .mavio(_, let auth) = destination, auth != .none else {
        return
    }

    guard let token, !token.isEmpty else {
        throw NetworkError.invalidRequest(reason: "Authenticated Mavio endpoints require a non-empty access token.")
    }
}
```

Pass `authorizationToken` into `requestPreparer.prepare`.

- [ ] **Step 5: Implement external Authorization stripping**

In `EndpointRequestPreparer.externalAmbientHeaderNames`, add `"authorization"`.

Keep `"x-goog-api-key"` out of that stripped set so Gemini direct init still works.

- [ ] **Step 6: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/testRefreshableEndpointWithoutAuthSessionFailsBeforeSending|EndpointAuthPolicyTests/testNoRefreshEndpointWithEmptyTokenFailsBeforeSending|EndpointAuthPolicyTests/testNoAuthEndpointOmitsTokenAndDoesNotRefreshOrNotify|EndpointPreparationTests/testExternalEndpointStripsExplicitAuthorizationHeader|EndpointPreparationTests/testExternalSensitiveIdentityHeadersMarkFinalRequestNonCacheable'
```

Then run app wiring compile/tests if available:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: Swift package tests pass. If the simulator destination is unavailable, record the exact xcodebuild failure in the final verification notes.

- [ ] **Step 7: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift \
        MavioTests/NetworkWiringTests.swift
git commit -m "fix: fail fast on missing auth and strip external authorization"
```

---

### Task 5: ExternalDestination IPv6 Literal Hardening

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing IPv6 literal tests**

Add to `EndpointPreparationTests` near local/private external destination tests:

```swift
func testExternalDestinationRejectsSpecialUseIPv6LiteralTargets() {
    let urls = [
        "https://[ff02::1]/upload",
        "https://[fec0::1]/upload",
        "https://[2001:db8::1]/upload",
        "https://[100::]/upload",
        "https://[2001:2::1]/upload"
    ]

    for urlString in urls {
        XCTAssertThrowsError(
            try ExternalDestination.https(URL(string: urlString)!),
            "Expected \(urlString) to be rejected"
        )
    }
}
```

Add a model-level percent-encoded equivalent if not already covered:

```swift
func testExternalDestinationRejectsPercentEncodedSpecialUseIPv6LiteralTargets() {
    let url = URL(string: "https://%5Bff02::1%5D/upload")!

    XCTAssertThrowsError(try ExternalDestination.https(url))
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointPreparationTests/testExternalDestinationRejectsSpecialUseIPv6LiteralTargets|EndpointModelTests/testExternalDestinationRejectsPercentEncodedSpecialUseIPv6LiteralTargets'
```

Expected: at least the raw literal special-use IPv6 cases currently pass validation and fail the test.

- [ ] **Step 3: Implement IPv6 denylist additions**

In `isUnsafeIPv6Address(_:)`, add checks:

```swift
let second = hextets[1]

if (first & 0xff00) == 0xff00 {
    return true
}

if (0xfec0...0xfeff).contains(first) {
    return true
}

if first == 0x2001 && second == 0x0db8 {
    return true
}

if first == 0x0100,
   hextets[1] == 0,
   hextets[2] == 0,
   hextets[3] == 0 {
    return true
}

if first == 0x2001 && second == 0x0002 {
    return true
}
```

Keep existing loopback, unspecified, embedded IPv4, link-local, and ULA checks.

- [ ] **Step 4: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointPreparationTests/testExternalDestinationRejectsSpecialUseIPv6LiteralTargets|EndpointPreparationTests/testExternalDestinationAcceptsPublicHTTPSTarget|EndpointPreparationTests/testExternalDestinationRejectsLocalAndPrivateNetworkTargets|EndpointModelTests/testExternalDestinationRejectsPercentEncodedSpecialUseIPv6LiteralTargets'
```

Expected: selected tests pass.

- [ ] **Step 5: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift
git commit -m "fix: reject special-use ipv6 external destinations"
```

---

### Task 6: Upload File Consistency Check

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing endpoint wiring tests**

Add to `MavioTests/NetworkWiringTests.swift` near Gemini direct file upload tests:

```swift
func testGeminiDirectFileUploadStoresExpectedFileSizeInUploadOptions() throws {
    let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
    let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temporaryDirectory) }
    let fileURL = temporaryDirectory.appendingPathComponent("clip.bin")
    let fileData = Data("clip-data".utf8)
    try fileData.write(to: fileURL)

    let endpoint = try GeminiUploadEndpoints.directFileUpload(uploadURL: uploadURL, fileURL: fileURL)

    guard case .uploadFile(let url, let options) = endpoint.task else {
        return XCTFail("Expected uploadFile task")
    }
    XCTAssertEqual(url, fileURL)
    XCTAssertEqual(options.expectedFileSize, Int64(fileData.count))
    XCTAssertEqual(endpoint.headers["Content-Length"], "\(fileData.count)")
}
```

- [ ] **Step 2: Write failing send-time consistency tests**

Add to `NetworkPipelineTests.swift` near upload file tests:

```swift
func testUploadFileWithExpectedSizeFailsWhenFileSizeChangesBeforeSend() async throws {
    let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temporaryDirectory) }
    let fileURL = temporaryDirectory.appendingPathComponent("payload.bin")
    try Data("old".utf8).write(to: fileURL)
    let session = StubNetworkSession(uploadResponse: response(status: .ok, data: Data()))
    let client = makeClient(session: session)
    try Data("changed".utf8).write(to: fileURL)
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/object")!),
        method: .post,
        task: .uploadFile(fileURL, options: UploadOptions(expectedFileSize: 3)),
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected invalidRequest")
    } catch NetworkError.invalidRequest(let reason) {
        XCTAssertTrue(reason.contains("size"))
    } catch {
        XCTFail("Expected invalidRequest, got \(error)")
    }

    XCTAssertEqual(await session.requestCount(), 0)
}
```

- [ ] **Step 3: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testUploadFileWithExpectedSizeFailsWhenFileSizeChangesBeforeSend'
```

Expected: compilation fails because `UploadOptions(expectedFileSize:)` does not exist.

Run app test if simulator is available after adding the wiring test; expected compile failure for missing `expectedFileSize`.

- [ ] **Step 4: Add expected file size to upload options**

In `NetworkTask.swift`, update `UploadOptions`:

```swift
public struct UploadOptions: Sendable, Equatable {
    public let progressCallbackQueue: DispatchQueue?
    public let expectedFileSize: Int64?

    public static let standard = UploadOptions()

    public init(
        progressCallbackQueue: DispatchQueue? = nil,
        expectedFileSize: Int64? = nil
    ) {
        self.progressCallbackQueue = progressCallbackQueue
        self.expectedFileSize = expectedFileSize
    }

    public static func == (lhs: UploadOptions, rhs: UploadOptions) -> Bool {
        lhs.progressCallbackQueue === rhs.progressCallbackQueue
            && lhs.expectedFileSize == rhs.expectedFileSize
    }
}
```

- [ ] **Step 5: Validate file size before upload dispatch**

In `EndpointPipeline.perform`, before each upload file call, validate:

```swift
try validateUploadFile(fileURL, expectedFileSize: options.expectedFileSize)
```

Add helper:

```swift
private func validateUploadFile(_ fileURL: URL, expectedFileSize: Int64?) throws {
    guard let expectedFileSize else {
        return
    }

    let attributes: [FileAttributeKey: Any]
    do {
        attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
    } catch {
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            throw NetworkError.fileNotFound(fileURL.path)
        }
        throw NetworkError.invalidRequest(reason: "Upload file attributes are unavailable.")
    }

    guard attributes[.type] as? FileAttributeType == .typeRegular else {
        throw NetworkError.invalidRequest(reason: "Upload file must be a regular file.")
    }

    guard let size = attributes[.size] as? NSNumber else {
        throw NetworkError.invalidRequest(reason: "Upload file size is unavailable.")
    }

    guard Int64(truncating: size) == expectedFileSize else {
        throw NetworkError.invalidRequest(reason: "Upload file size changed before send.")
    }
}
```

Keep `URLSessionNetworkSession.makeUploadTask` existence check as a lower-level safety net.

- [ ] **Step 6: Set expected size in Gemini file upload**

In `GeminiUploadRequests.makeDirectFileUpload(uploadURL:contentLength:task:)`, either accept `NetworkTask` that already carries options or change the file overload to construct:

```swift
task: .uploadFile(
    fileURL,
    options: UploadOptions(expectedFileSize: Int64(fileSize))
)
```

Keep `.uploadData` unchanged.

- [ ] **Step 7: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testUploadFileWithExpectedSizeFailsWhenFileSizeChangesBeforeSend|NetworkPipelineTests/testEndpointResponseBodyLimitIsPassedToUploadFileTransport|NetworkPipelineTests/testURLSessionUploadFileWithMissingFileReportsProgressThenRequestFailed'
```

Run app wiring test if simulator is available:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadStoresExpectedFileSizeInUploadOptions
```

Expected: selected package tests pass; app test passes when simulator is available.

- [ ] **Step 8: Commit**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift \
        Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift \
        Mavio/Requests/GeminiUploadRequests.swift \
        Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift \
        MavioTests/NetworkWiringTests.swift
git commit -m "fix: validate file upload size consistency"
```

---

### Task 7: Protocol Header Follow-Up Issue Check

**Files:**
- Review: `docs/superpowers/issues/2026-06-24-network-protocol-header-typed-policy-followup.md`
- No production code changes.

- [ ] **Step 1: Verify issue records the user decision**

Run:

```bash
rg -n "Protocol Header|Content-Length|typed policy|Requires human API decision" docs/superpowers/issues/2026-06-24-network-protocol-header-typed-policy-followup.md
```

Expected: output includes the issue title, `Content-Length`, and `Requires human API decision`.

- [ ] **Step 2: Commit only if edits were needed**

If the issue already matches the approved decision, do not commit. If wording needed correction:

```bash
git add docs/superpowers/issues/2026-06-24-network-protocol-header-typed-policy-followup.md
git commit -m "docs: clarify protocol header follow-up"
```

---

### Task 8: Network Governance Follow-Up Issue Check

**Files:**
- Review: `docs/superpowers/issues/2026-06-24-network-test-documentation-governance-followup.md`
- No production code changes.

- [ ] **Step 1: Verify governance issue records deferred work**

Run:

```bash
rg -n "source-shape|streaming response stop|compile-probe|background URLSession|stale network plan" docs/superpowers/issues/2026-06-24-network-test-documentation-governance-followup.md
```

Expected: output includes each deferred governance category.

- [ ] **Step 2: Commit only if edits were needed**

If the issue already matches the approved decision, do not commit. If wording needed correction:

```bash
git add docs/superpowers/issues/2026-06-24-network-test-documentation-governance-followup.md
git commit -m "docs: clarify network governance follow-up"
```

---

## Final Verification

- [ ] **Step 1: Run full package tests**

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all XCTest cases pass with 0 failures.

- [ ] **Step 2: Run app network wiring tests when available**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: app network wiring tests pass. If the simulator destination is unavailable, capture and report the exact failure.

- [ ] **Step 3: Inspect git state**

```bash
git status --short
git log --oneline -8
```

Expected: only intentional commits from this plan appear after `e996cd5`.

## Plan Self-Review

- Spec coverage: tasks 1-6 cover all approved production remediation items; tasks 7-8 cover deferred issue tracking.
- Placeholder scan: no unresolved placeholder markers or unspecified implementation step remains.
- Type consistency: new names are `EndpointTransportRetryPolicy`, `transportRetryPolicy`, and `UploadOptions.expectedFileSize`; later tasks use the same names.
