# Network Strict Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix every confirmed strict-review finding in `MavioNetwork` by making response limits enforce during transport, tightening auth replay side effects, strengthening compile probes, and cleaning small maintenance risks.

**Architecture:** Response size enforcement moves from pipeline-only validation into the production `URLSessionNetworkSession` path through limit-aware `NetworkSession` APIs and streaming accumulation. Auth replay semantics stay in `NetworkClient+EndpointPipeline` but skip proactive auth when a retry already carries an explicit token and use a high-level once-only retry notification context. Public API regression protection moves toward a default SwiftPM compile probe, while low-risk cleanup stays isolated.

**Tech Stack:** Swift 5.10, SwiftPM package tests, XCTest, URLSession/URLProtocol, iOS app `xcodebuild build-for-testing`.

---

## File Map

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`: add response-limit-aware session methods and production URLSession streaming implementation.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`: pass endpoint response limit to session, keep defensive post-read check, prioritize refreshable 401 semantics, skip proactive auth for explicit token overrides, and gate replay-401 failure reporting.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`: add high-level once-only refresh failure notification context if needed.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`: snapshot task under lock before cancelling.
- Modify package tests:
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
  - `Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift` if test fakes need protocol updates.
- Delete app empty files:
  - `Mavio/Networking/NetworkCore.swift`
  - `Mavio/Networking/NetworkTypeAliases.swift`
- Parent repo commits must update `Packages/MavioNetwork` pointer whenever package HEAD advances.

---

### Task 1: Transport-Time Response Body Limit

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing URLSession-backed tests**

Add tests that use a real `URLSessionNetworkSession` with an internal custom `URLProtocol`, not `StubNetworkSession`.

The tests must cover:

```swift
func testURLSessionDataResponseStopsWhenResponseBodyLimitIsExceeded() async throws {
    ResponseLimitURLProtocol.state.reset(
        chunks: [
            Data(repeating: UInt8(ascii: "a"), count: 3),
            Data(repeating: UInt8(ascii: "b"), count: 3),
            Data(repeating: UInt8(ascii: "c"), count: 3)
        ],
        status: .ok
    )
    let sessionOwner = URLSessionNetworkSession.makeCustomSession { configuration in
        configuration.protocolClasses = [ResponseLimitURLProtocol.self]
    }
    defer { sessionOwner.invalidateAndCancel() }
    let client = makeClient(session: URLSessionNetworkSession(managedSession: sessionOwner))
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://limit.example.test/data")!),
        method: .get,
        responseBodyLimit: .bytes(5),
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected responseTooLarge")
    } catch NetworkError.responseTooLarge(let byteCount, let limit) {
        XCTAssertGreaterThan(byteCount, limit)
        XCTAssertEqual(limit, 5)
    }

    let deliveredChunkCount = await ResponseLimitURLProtocol.state.deliveredChunkCount()
    XCTAssertLessThan(deliveredChunkCount, 3)
    XCTAssertTrue(await ResponseLimitURLProtocol.state.didStopLoading())
}

func testURLSessionUploadResponseStopsWhenResponseBodyLimitIsExceeded() async throws {
    ResponseLimitURLProtocol.state.reset(
        chunks: [
            Data(repeating: UInt8(ascii: "u"), count: 4),
            Data(repeating: UInt8(ascii: "v"), count: 4)
        ],
        status: .ok
    )
    let sessionOwner = URLSessionNetworkSession.makeCustomSession { configuration in
        configuration.protocolClasses = [ResponseLimitURLProtocol.self]
    }
    defer { sessionOwner.invalidateAndCancel() }
    let client = makeClient(session: URLSessionNetworkSession(managedSession: sessionOwner))
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://limit.example.test/upload")!),
        method: .post,
        task: .uploadData(Data("body".utf8)),
        replayPolicy: .replaySafe,
        responseBodyLimit: .bytes(5),
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected responseTooLarge")
    } catch NetworkError.responseTooLarge(let byteCount, let limit) {
        XCTAssertGreaterThan(byteCount, limit)
        XCTAssertEqual(limit, 5)
    }

    XCTAssertTrue(await ResponseLimitURLProtocol.state.didStopLoading())
}
```

Add a helper protocol state shaped like:

```swift
private final class ResponseLimitURLProtocol: URLProtocol {
    static let state = ResponseLimitProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "limit.example.test"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Task {
            await Self.state.start(self)
        }
    }

    override func stopLoading() {
        Task {
            await Self.state.recordStop()
        }
    }
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSession(DataResponseStopsWhenResponseBodyLimitIsExceeded|UploadResponseStopsWhenResponseBodyLimitIsExceeded)'
```

Expected: FAIL because current production `URLSessionNetworkSession` reads full responses through `URLSession.data(for:)` / `upload(for:)` before the pipeline checks `ResponseBodyLimit`.

- [ ] **Step 3: Add limit-aware `NetworkSession` APIs**

Change protocol methods in `NetworkSession.swift` to include a limit:

```swift
public protocol NetworkSession: Sendable {
    func data(
        for request: URLRequest,
        responseBodyLimit: ResponseBodyLimit
    ) async throws -> (Data, HTTPURLResponse)

    func upload(
        for request: URLRequest,
        body: UploadBody,
        responseBodyLimit: ResponseBodyLimit,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, HTTPURLResponse)

    func removeCachedResponse(for request: URLRequest) async
}
```

Add compatibility default overloads so non-production test sessions can be updated incrementally:

```swift
public extension NetworkSession {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await data(for: request, responseBodyLimit: .unlimited)
    }

    func upload(
        for request: URLRequest,
        body: UploadBody,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, HTTPURLResponse) {
        try await upload(
            for: request,
            body: body,
            responseBodyLimit: .unlimited,
            progress: progress
        )
    }

    func removeCachedResponse(for request: URLRequest) async {}
}
```

Worker note: If this creates ambiguity with existing conformers, update package test fakes to implement the new limit-aware methods directly.

- [ ] **Step 4: Pass endpoint limit from pipeline**

In `NetworkClient+EndpointPipeline.perform`, call:

```swift
case .plain, .body:
    return try await networkSession.data(
        for: prepared.urlRequest,
        responseBodyLimit: prepared.responseBodyLimit
    )
case .uploadFile(let fileURL, let options):
    return try await networkSession.upload(
        for: prepared.urlRequest,
        body: .file(fileURL),
        responseBodyLimit: prepared.responseBodyLimit,
        progress: progressCallback(progressRelay, using: options)
    )
case .uploadData(let bodyData, let options):
    return try await networkSession.upload(
        for: prepared.urlRequest,
        body: .data(bodyData),
        responseBodyLimit: prepared.responseBodyLimit,
        progress: progressCallback(progressRelay, using: options)
    )
```

Add `responseBodyLimit` to `PreparedRequest` or pass the endpoint into `perform`; prefer adding to `PreparedRequest` only if it keeps call sites smaller.

- [ ] **Step 5: Implement streaming collection in URLSession production path**

Use URLSession async bytes/tasks rather than `urlSession.data(for:)` for limit-bound requests. A concrete acceptable implementation:

```swift
private func collectResponse(
    for request: URLRequest,
    responseBodyLimit: ResponseBodyLimit,
    taskFactory: (URLRequest) async throws -> (URLSession.AsyncBytes, URLResponse)
) async throws -> (Data, HTTPURLResponse) {
    let (bytes, response) = try await taskFactory(request)
    guard let httpResponse = response as? HTTPURLResponse else {
        throw NetworkError.invalidResponse
    }

    let limit = responseBodyLimit.byteLimit
    var data = Data()
    for try await byte in bytes {
        data.append(byte)
        if let limit, data.count > limit {
            throw NetworkError.responseTooLarge(byteCount: data.count, limit: limit)
        }
    }

    return (data, httpResponse)
}
```

If the available SDK lacks async bytes APIs for upload responses, use a private `URLSessionDataDelegate` collector that owns one task, appends chunks, cancels when `data.count > limit`, and resumes its continuation exactly once. The collector must not interfere with `DefaultSafeRedirectDelegate` cache prevention and redirect behavior.

- [ ] **Step 6: Preserve defensive pipeline limit check**

Keep `enforceResponseBodyLimit` in the pipeline as a second line of defense for custom `NetworkSession` implementations that ignore the limit. This check must not be the only production enforcement.

- [ ] **Step 7: Run focused and full package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSession(DataResponseStopsWhenResponseBodyLimitIsExceeded|UploadResponseStopsWhenResponseBodyLimitIsExceeded|SuccessfulResponseBodyLargerThanEndpointLimitThrowsResponseTooLarge|UnlimitedResponseBodyLimitAllowsLargeInMemoryBody|ResponseBodyEqualToEndpointLimitIsAllowed)'
swift test --package-path Packages/MavioNetwork
```

Expected: focused tests pass; full package suite passes.

- [ ] **Step 8: Commit package changes**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork Tests/MavioNetworkTests
git -C Packages/MavioNetwork commit -m "fix: enforce response body limits during transport"
```

---

### Task 2: Auth Replay Semantics and Once-Only Replay Failure

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift` if the high-level context needs coordinator-owned gate plumbing.
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift`

- [ ] **Step 1: Add failing test for token override skipping proactive auth**

Add a test using `EndpointTokenProviderSpy` where the first request returns 401, `.forceRefresh` returns `"new-token"`, and any subsequent `.reuseIfValid` after the retry would fail the test.

Expected request headers:

```swift
XCTAssertEqual(authorizationHeaders, ["Bearer old-token", "Bearer new-token"])
XCTAssertEqual(await provider.refreshCallCountValue(), 1)
XCTAssertEqual(await provider.reuseAccessTokenCallCountValue(), 1)
```

If the current spy does not count policy calls, add a policy recorder to the spy and assert the retry attempt does not call `.reuseIfValid` after `.forceRefresh`.

- [ ] **Step 2: Add failing test for concurrent replay 401 reporting once**

Create two concurrent refreshable sends that share one successful refresh and then both replay with the fresh token but still receive 401.

The test should assert:

```swift
XCTAssertEqual(await provider.refreshCallCountValue(), 1)
XCTAssertEqual(await provider.onRefreshFailedCallCountValue(), 1)
```

It should also assert both callers receive `NetworkError.unauthorized`, not `responseTooLarge` or a transport error.

- [ ] **Step 3: Add failing test for oversized refreshable 401 preserving auth semantics**

Use a body larger than `ResponseBodyLimit.default`:

```swift
let body = Data(repeating: UInt8(ascii: "x"), count: 10 * 1024 * 1024 + 1)
```

For `.mavio(..., .refreshable)`, first response is 401 with that body, refresh succeeds, retry returns 200. Assert the request succeeds and refresh count is 1.

- [ ] **Step 4: Run focused tests and confirm failures**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/test(RefreshReplaySkipsProactiveReuseWhenTokenOverrideIsPresent|ConcurrentReplayUnauthorizedAfterSharedRefreshNotifiesOnce|RefreshableOversized401StillRefreshesAndRetries)'
```

Expected: FAIL on current code.

- [ ] **Step 5: Skip proactive auth when an override exists**

In `execute`, replace unconditional proactive refresh with:

```swift
let proactiveRefresh: ProactiveRefreshResult
if authorizationTokenOverride == nil {
    proactiveRefresh = try await refreshTokenBestEffortIfNeeded(
        for: endpoint.destination,
        hasRetriedAfterRefresh: hasRetriedAfterRefresh
    )
} else {
    proactiveRefresh = .none
}
```

Keep `authorizationTokenOverride ?? proactiveRefresh.token` when preparing the request.

- [ ] **Step 6: Move refreshable 401 classification before general body-limit failure**

After receiving `httpResponse`, before throwing `responseTooLarge`, allow this special case:

```swift
let isRefreshableUnauthorized = isRefreshableUnauthorized(endpoint, statusCode: httpResponse.statusCode)
if !isRefreshableUnauthorized {
    try enforceResponseBodyLimit(endpoint.responseBodyLimit, byteCount: data.count)
}
```

Implement `isRefreshableUnauthorized` in the pipeline:

```swift
func isRefreshableUnauthorized<Response: Sendable>(
    _ endpoint: Endpoint<Response>,
    statusCode: Int
) -> Bool {
    if case .mavio(_, .refreshable) = endpoint.destination,
       HTTPStatusCode(rawValue: statusCode) == .unauthorized,
       allowsReplayAfterRefresh(endpoint) {
        return true
    }
    return false
}
```

The later `classifyFailure` path must still build `UnauthorizedFailureBody(data: data)`, which uses retained-body truncation.

- [ ] **Step 7: Add high-level once-only replay notification context**

Extend auth/retry context without exposing `TokenRefreshFailureReportGate` in the pipeline. One acceptable shape:

```swift
@_spi(AuthSessionRefreshLoading)
public final class AuthSessionRefreshFailureReporter: @unchecked Sendable {
    private let lock = NSLock()
    private var hasReported = false

    public init() {}

    public func markReportedIfNeeded() -> Bool {
        lock.withLock {
            guard !hasReported else { return false }
            hasReported = true
            return true
        }
    }
}
```

Update `AuthSessionAccessToken.refreshed` or a new internal retry context so `.forceRefresh` can return both the token and reporter. The pipeline `AuthRetryTokenContext` should hold:

```swift
private struct AuthRetryTokenContext {
    let authorizationToken: String
    let failureReporter: AuthSessionRefreshFailureReporter?

    func notifyRefreshFailure(using authSession: any AuthSessionRefreshing) async throws {
        try Task.checkCancellation()
        guard failureReporter?.markReportedIfNeeded() ?? true else {
            return
        }
        await authSession.handleRefreshFailure()
    }
}
```

Worker may instead add a high-level method on `AuthSessionRefreshing` if it preserves the same rule: no endpoint-pipeline reference to `TokenRefreshFailureReportGate`, and repeated replay 401 for the same refresh result reports once.

- [ ] **Step 8: Run focused and full package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests'
swift test --package-path Packages/MavioNetwork --filter 'TokenRefreshCoordinatorTests'
swift test --package-path Packages/MavioNetwork
```

Expected: all pass.

- [ ] **Step 9: Commit package changes**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth Sources/MavioNetwork/Core Tests/MavioNetworkTests
git -C Packages/MavioNetwork commit -m "fix: tighten auth replay refresh semantics"
```

---

### Task 3: Default External Compile Probe

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Add default compile probe test**

Keep the existing mutation probe opt-in if it is slow, but add a new always-on test:

```swift
func testExternalConsumerCompileProbeCoversPublicAPIAndSPIBoundary() throws {
    let packageRoot = packageRoot()
    let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("MavioNetworkExternalProbe-\(UUID().uuidString)", isDirectory: true)
    let sourceDirectory = temporaryDirectory
        .appendingPathComponent("Sources", isDirectory: true)
        .appendingPathComponent("MavioNetworkExternalProbe", isDirectory: true)
    try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

    try externalProbePackageManifest(packageRoot: packageRoot).write(
        to: temporaryDirectory.appendingPathComponent("Package.swift"),
        atomically: true,
        encoding: .utf8
    )
    try externalProbeMainSource().write(
        to: sourceDirectory.appendingPathComponent("main.swift"),
        atomically: true,
        encoding: .utf8
    )

    let result = try runSwiftBuild(
        packagePath: temporaryDirectory,
        scratchPath: temporaryDirectory.appendingPathComponent(".build", isDirectory: true)
    )
    XCTAssertEqual(result.exitCode, 0, result.output)
}
```

The source must compile as a normal external consumer:

```swift
import Foundation
import MavioNetwork

let endpoint = Endpoint<Data>(
    destination: .external(try ExternalDestination.https(URL(string: "https://uploads.example.com/raw")!)),
    method: .get,
    responseBodyLimit: .bytes(1024),
    responseDecoder: .rawData
)
_ = endpoint.responseBodyLimit

let error = NetworkError.responseTooLarge(byteCount: 2048, limit: 1024)
if case .responseTooLarge(let byteCount, let limit) = error {
    print("\(byteCount):\(limit)")
}

struct AuthConsumer: AuthSessionRefreshing {
    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        .current("token")
    }

    func handleRefreshFailure() async {}
}
```

- [ ] **Step 2: Add negative non-SPI boundary probe**

Add a second source file or second temporary package that tries to conform to `AuthSessionRefreshLoading` without SPI import:

```swift
import MavioNetwork

struct Loader: AuthSessionRefreshLoading {
    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        AuthSessionRefreshResult(accessToken: "token")
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {}
}
```

Run `swift build` and assert nonzero exit code plus output containing `cannot find type 'AuthSessionRefreshLoading' in scope`.

- [ ] **Step 3: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testExternalConsumerCompileProbeCoversPublicAPIAndSPIBoundary
```

Expected: PASS. Runtime should stay reasonable because the probe is one tiny SwiftPM executable.

- [ ] **Step 4: Run full package tests and commit**

```bash
swift test --package-path Packages/MavioNetwork
git -C Packages/MavioNetwork add Tests/MavioNetworkTests/EndpointModelTests.swift
git -C Packages/MavioNetwork commit -m "test: run external API compile probe by default"
```

---

### Task 4: Maintenance Cleanup

**Files:**
- Delete: `Mavio/Networking/NetworkCore.swift`
- Delete: `Mavio/Networking/NetworkTypeAliases.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift` only if app source guard references deleted files.

- [ ] **Step 1: Delete app empty files**

```bash
git rm Mavio/Networking/NetworkCore.swift Mavio/Networking/NetworkTypeAliases.swift
```

Do not delete `Packages/MavioNetwork/Sources/MavioNetwork/MavioNetwork.swift`.

- [ ] **Step 2: Tighten `TokenRefreshFlight.task` snapshot reads**

In `TokenRefreshCoordinator.swift`, change cancellation paths from reading `task` after unlocking:

```swift
var taskToCancel: Task<AuthSessionRefreshResult, Error>?
lock.lock()
if result == nil, activeWaiters.isEmpty, !didRequestTaskCancellation {
    didRequestTaskCancellation = true
    taskToCancel = task
}
lock.unlock()

taskToCancel?.cancel()
```

Apply this to both:

- `register(_:waiterID:)`
- `cancelWaiter(_:)`

Do not resume continuations or await while holding the lock.

- [ ] **Step 3: Run focused and app build tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
xcodebuild build-for-testing -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator'
```

Expected: package focused tests pass; app build succeeds without references to deleted files.

- [ ] **Step 4: Commit package and parent changes**

If package changed:

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift
git -C Packages/MavioNetwork commit -m "chore: tighten token refresh task cancellation"
```

Then parent:

```bash
git add Mavio/Networking/NetworkCore.swift Mavio/Networking/NetworkTypeAliases.swift Packages/MavioNetwork
git commit -m "chore: clean network maintenance leftovers"
```

---

### Task 5: Final Verification and Review

**Files:**
- No planned code changes unless final review finds a blocker.

- [ ] **Step 1: Run full package tests**

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all tests pass, including the default external compile probe.

- [ ] **Step 2: Run app build-for-testing**

```bash
xcodebuild build-for-testing -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator'
```

Expected: succeeds. If concrete simulator tests are still unavailable, report the environment limitation explicitly.

- [ ] **Step 3: Run source-risk grep**

```bash
rg -n "URLSession\\.data\\(for:|upload\\(for: request, from|authorizationTokenOverride: retry\\.authorizationToken|TokenRefreshFailureReportGate|TokenRefreshFlightContext\\(|NetworkCore.swift|NetworkTypeAliases.swift|RUN_COMPILE_PROBES" Packages/MavioNetwork/Sources/MavioNetwork Packages/MavioNetwork/Tests/MavioNetworkTests Mavio/Networking MavioTests
```

Expected:

- no production `URLSession.data(for:)` path for limit-bound requests
- no endpoint-pipeline dependency on `TokenRefreshFailureReportGate` or `TokenRefreshFlightContext`
- no app empty files
- no critical compile probe gated only by `RUN_COMPILE_PROBES`

- [ ] **Step 4: Dispatch final read-only review**

Ask a reviewer to verify the full remediation against `docs/superpowers/specs/2026-06-23-network-strict-review-remediation-design.md`.

Required review dimensions:

- transport-time response body limit truly prevents full materialization
- refreshable 401 semantics are preserved
- replay with explicit token override skips proactive auth
- repeated replay 401 reports refresh failure once
- compile probe runs by default
- maintenance cleanup does not remove active API

- [ ] **Step 5: Commit parent package pointer if needed**

If package HEAD advanced after the last parent commit:

```bash
git add Packages/MavioNetwork
git commit -m "chore: update network strict remediation package pointer"
```

Do not create an empty commit.
