# iOS NetworkClient Owned Session Lifecycle Implementation Plan

> Implemented on 2026-06-29. Retained as execution history; do not execute unchecked steps directly. Current runtime truth is `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`, `NetworkClient+EndpointPipeline.swift`, and `docs/superpowers/issues/2026-06-29-ios-networkclient-owned-session-lifecycle-deferred.md`.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add deterministic owned-session lifecycle semantics to iOS `NetworkClient` with a synchronous idempotent `close()` API.

**Architecture:** Keep `NetworkClient` as a value type, but add a private shared lifecycle reference that records open/closed state and optional owned `ManagedURLSession` responsibility. Public send entry points call `ensureOpen()` before auth or transport work; `close()` marks the lifecycle closed and invalidates only owned sessions.

**Tech Stack:** Swift Package Manager, XCTest, `URLSession`, existing `ManagedURLSession`, `NetworkSession`, and `Endpoint` test helpers.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
  - Add `NetworkClientSessionOwnership`.
  - Add the private lifecycle box.
  - Wire initializers to owned or borrowed lifecycle semantics.
  - Add `close()` and `ensureOpen()`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
  - Guard public send and refresh entry points with `ensureOpen()`.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Add lifecycle ownership, closed fail-fast, concurrent close, and in-flight cancellation tests.
  - Reuse existing `RecordingURLSession`, `StubNetworkSession`, and endpoint helpers.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
  - Extend the public consumer compile probe so the new ownership enum and default borrowed initializer shape compile outside the package.
- Modify `docs/superpowers/issues/2026-06-29-ios-networkclient-owned-session-lifecycle-deferred.md`
  - Mark the reopened C8 issue as planned and link the approved spec and implementation plan.

## Task 1: Add Red Tests For Ownership And Shared Close State

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing ownership tests**

Insert these tests near the existing URLSession ownership tests, after `testURLSessionNetworkSessionRetainsManagedOwner()`:

```swift
    func testNetworkClientOwnedManagedSessionCloseInvalidatesOnce() throws {
        let recordingSession = RecordingURLSession()
        let managedSession = ManagedURLSession(urlSession: recordingSession)
        let client = NetworkClient(
            environment: try makeTestEnvironment(),
            authSession: nil,
            deviceInfo: makeTestDeviceInfo(),
            managedSession: managedSession,
            sessionOwnership: .owned
        )

        client.close()
        client.close()

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 1)
        XCTAssertEqual(recordingSession.finishTasksAndInvalidateCallCount, 0)
    }

    func testNetworkClientBorrowedManagedSessionCloseDoesNotInvalidateExternalSession() throws {
        let recordingSession = RecordingURLSession()
        let managedSession = ManagedURLSession(urlSession: recordingSession)
        let client = NetworkClient(
            environment: try makeTestEnvironment(),
            authSession: nil,
            deviceInfo: makeTestDeviceInfo(),
            managedSession: managedSession
        )

        client.close()

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 0)
        XCTAssertEqual(recordingSession.finishTasksAndInvalidateCallCount, 0)
    }

    func testNetworkClientCloseStateIsSharedAcrossStructCopies() throws {
        let recordingSession = RecordingURLSession()
        let managedSession = ManagedURLSession(urlSession: recordingSession)
        let original = NetworkClient(
            environment: try makeTestEnvironment(),
            authSession: nil,
            deviceInfo: makeTestDeviceInfo(),
            managedSession: managedSession,
            sessionOwnership: .owned
        )
        let copy = original

        copy.close()
        original.close()

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 1)
    }

    func testNetworkClientConcurrentCloseInvalidatesOwnedSessionOnce() async throws {
        let recordingSession = RecordingURLSession()
        let managedSession = ManagedURLSession(urlSession: recordingSession)
        let client = NetworkClient(
            environment: try makeTestEnvironment(),
            authSession: nil,
            deviceInfo: makeTestDeviceInfo(),
            managedSession: managedSession,
            sessionOwnership: .owned
        )

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<32 {
                group.addTask {
                    client.close()
                }
            }
        }

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 1)
    }
```

Also add these helpers near the other private test helpers:

```swift
private func makeTestEnvironment() throws -> NetworkEnvironment {
    try NetworkEnvironment(
        baseURL: URL(string: "https://api.mavio.test")!,
        isDebug: false
    )
}

private func makeTestDeviceInfo() -> StaticDeviceInfoProvider {
    StaticDeviceInfoProvider(
        appCode: "com.mavio.test",
        appVersion: "1.0",
        appPlatform: "iPhone",
        appPlatformVersion: "17.0"
    )
}
```

- [ ] **Step 2: Run the focused tests and verify red**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientOwnedManagedSessionCloseInvalidatesOnce|NetworkPipelineTests/testNetworkClientBorrowedManagedSessionCloseDoesNotInvalidateExternalSession|NetworkPipelineTests/testNetworkClientCloseStateIsSharedAcrossStructCopies|NetworkPipelineTests/testNetworkClientConcurrentCloseInvalidatesOwnedSessionOnce'
```

Expected: fail to compile because `NetworkClientSessionOwnership`, `sessionOwnership:`, and `close()` do not exist.

## Task 2: Implement Minimal Lifecycle API

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`

- [ ] **Step 1: Add the public ownership enum**

Insert this before `public struct NetworkClient`:

```swift
public enum NetworkClientSessionOwnership: Sendable {
    case owned
    case borrowed
}
```

- [ ] **Step 2: Add the private lifecycle box**

Insert this after the ownership enum:

```swift
private final class NetworkClientLifecycle: @unchecked Sendable {
    private let lock = NSLock()
    private let sessionOwner: ManagedURLSession?
    private let sessionOwnership: NetworkClientSessionOwnership
    private var closed = false

    init(
        sessionOwner: ManagedURLSession?,
        sessionOwnership: NetworkClientSessionOwnership
    ) {
        self.sessionOwner = sessionOwner
        self.sessionOwnership = sessionOwnership
    }

    func close() {
        let shouldInvalidate = lock.withLock {
            guard !closed else {
                return false
            }

            closed = true
            return sessionOwnership == .owned
        }

        if shouldInvalidate {
            sessionOwner?.invalidateAndCancel()
        }
    }

    func ensureOpen() throws {
        let isClosed = lock.withLock {
            closed
        }

        if isClosed {
            throw NetworkError.invalidRequest(reason: "Network client is closed.")
        }
    }
}
```

- [ ] **Step 3: Add lifecycle storage and methods to `NetworkClient`**

Change the stored properties to include:

```swift
    let sessionOwner: ManagedURLSession?
    private let lifecycle: NetworkClientLifecycle
    let retrySleeper: RetrySleeper
```

Add these methods inside `NetworkClient`:

```swift
    public func close() {
        lifecycle.close()
    }

    func ensureOpen() throws {
        try lifecycle.ensureOpen()
    }
```

- [ ] **Step 4: Wire the convenience initializer as owned**

In the `sessionConfiguration` initializer, change the internal call to:

```swift
        self.init(
            environment: environment,
            authSession: authSession,
            deviceInfo: deviceInfo,
            logger: logger,
            jsonEncoderFactory: jsonEncoderFactory,
            managedSession: sessionOwner,
            sessionOwnership: .owned,
            retrySleeper: { @Sendable duration in
                try await Self.defaultRetrySleeper(for: duration)
            }
        )
```

- [ ] **Step 5: Add borrowed default to the public managed-session initializer**

Replace the public managed-session initializer signature and body with:

```swift
    public init(
        environment: NetworkEnvironment,
        authSession: (any AuthSessionRefreshing)?,
        deviceInfo: any DeviceInfoProviding,
        logger: any NetworkLogging = NoopNetworkLogger(),
        jsonEncoderFactory: JSONEncoderFactory = .default,
        managedSession sessionOwner: ManagedURLSession,
        sessionOwnership: NetworkClientSessionOwnership = .borrowed
    ) {
        self.init(
            environment: environment,
            authSession: authSession,
            deviceInfo: deviceInfo,
            logger: logger,
            jsonEncoderFactory: jsonEncoderFactory,
            managedSession: sessionOwner,
            sessionOwnership: sessionOwnership,
            retrySleeper: { @Sendable duration in
                try await Self.defaultRetrySleeper(for: duration)
            }
        )
    }
```

- [ ] **Step 6: Wire internal managed-session and custom-session initializers**

Change the internal managed-session initializer signature and assignments to:

```swift
    init(
        environment: NetworkEnvironment,
        authSession: (any AuthSessionRefreshing)?,
        deviceInfo: any DeviceInfoProviding,
        logger: any NetworkLogging = NoopNetworkLogger(),
        jsonEncoderFactory: JSONEncoderFactory = .default,
        managedSession sessionOwner: ManagedURLSession,
        sessionOwnership: NetworkClientSessionOwnership,
        retrySleeper: @escaping RetrySleeper
    ) {
        self.environment = environment
        self.authSession = authSession
        self.deviceInfo = deviceInfo
        self.logger = logger
        self.jsonEncoderFactory = jsonEncoderFactory
        self.sessionOwner = sessionOwner
        self.lifecycle = NetworkClientLifecycle(
            sessionOwner: sessionOwner,
            sessionOwnership: sessionOwnership
        )
        self.networkSession = URLSessionNetworkSession(managedSession: sessionOwner)
        self.retrySleeper = retrySleeper
    }
```

In the internal `networkSession` initializer, add:

```swift
        self.sessionOwner = nil
        self.lifecycle = NetworkClientLifecycle(
            sessionOwner: nil,
            sessionOwnership: .borrowed
        )
        self.retrySleeper = retrySleeper
```

- [ ] **Step 7: Run the ownership tests and verify green**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientOwnedManagedSessionCloseInvalidatesOnce|NetworkPipelineTests/testNetworkClientBorrowedManagedSessionCloseDoesNotInvalidateExternalSession|NetworkPipelineTests/testNetworkClientCloseStateIsSharedAcrossStructCopies|NetworkPipelineTests/testNetworkClientConcurrentCloseInvalidatesOwnedSessionOnce'
```

Expected: pass.

- [ ] **Step 8: Commit Task 2**

Run:

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift \
  Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "feat: add ios network client lifecycle close"
```

## Task 3: Add Red Tests For Closed Client Fail-Fast Behavior

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add fail-fast tests**

Insert these tests near the ownership tests from Task 1:

```swift
    func testNetworkClientSendAfterCloseFailsBeforeTouchingNetworkSession() async throws {
        let session = StubNetworkSession()
        let client = makeClient(session: session)
        let endpoint = Endpoint<Data>(
            destination: .mavio(path: try MavioPath.dynamic("/closed"), auth: .none),
            method: .get,
            responseDecoder: .rawData
        )

        client.close()

        do {
            _ = try await client.send(endpoint)
            XCTFail("Expected closed client send to fail")
        } catch NetworkError.invalidRequest(let reason) {
            XCTAssertEqual(reason, "Network client is closed.")
        } catch {
            XCTFail("Expected invalidRequest for closed client, got \(error)")
        }

        XCTAssertEqual(await session.requestCount(), 0)
    }

    func testNetworkClientRefreshAfterCloseFailsBeforeTouchingAuthSession() async throws {
        let authSession = CountingAuthSession()
        let session = StubNetworkSession()
        let client = makeClient(
            session: session,
            authSession: authSession,
            logger: NoopNetworkLogger()
        )

        client.close()

        do {
            _ = try await client.refreshTokenIfNeeded()
            XCTFail("Expected closed client refresh to fail")
        } catch NetworkError.invalidRequest(let reason) {
            XCTAssertEqual(reason, "Network client is closed.")
        } catch {
            XCTFail("Expected invalidRequest for closed client, got \(error)")
        }

        XCTAssertEqual(await authSession.accessTokenCallCount(), 0)
        XCTAssertEqual(await session.requestCount(), 0)
    }
```

Add this helper near the other private test doubles:

```swift
private actor CountingAuthSession: AuthSessionRefreshing {
    private var accessTokenCalls = 0

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        accessTokenCalls += 1
        return .current("token")
    }

    func handleRefreshFailure() async {}

    func accessTokenCallCount() -> Int {
        accessTokenCalls
    }
}
```

- [ ] **Step 2: Run the focused tests and verify red**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientSendAfterCloseFailsBeforeTouchingNetworkSession|NetworkPipelineTests/testNetworkClientRefreshAfterCloseFailsBeforeTouchingAuthSession'
```

Expected: fail because closed clients still enter the send and refresh paths.

## Task 4: Guard Public Send And Refresh Entrypoints

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add `ensureOpen()` at public entry boundaries**

At the top of `send(_:progress:)`, insert:

```swift
        try ensureOpen()
```

The method should begin:

```swift
    func send<Response: Sendable>(
        _ endpoint: Endpoint<Response>,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> Response {
        try ensureOpen()

        let progressRelay = NetworkProgressRelay(progress: progress)
        defer { progressRelay.cancel() }
```

At the top of `refreshTokenIfNeeded()`, insert `try ensureOpen()` before `Task.checkCancellation()`:

```swift
    @discardableResult
    func refreshTokenIfNeeded() async throws -> String {
        try ensureOpen()
        try Task.checkCancellation()
```

- [ ] **Step 2: Run the fail-fast tests and verify green**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientSendAfterCloseFailsBeforeTouchingNetworkSession|NetworkPipelineTests/testNetworkClientRefreshAfterCloseFailsBeforeTouchingAuthSession'
```

Expected: pass.

- [ ] **Step 3: Run lifecycle and fail-fast tests together**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientOwnedManagedSessionCloseInvalidatesOnce|NetworkPipelineTests/testNetworkClientBorrowedManagedSessionCloseDoesNotInvalidateExternalSession|NetworkPipelineTests/testNetworkClientCloseStateIsSharedAcrossStructCopies|NetworkPipelineTests/testNetworkClientConcurrentCloseInvalidatesOwnedSessionOnce|NetworkPipelineTests/testNetworkClientSendAfterCloseFailsBeforeTouchingNetworkSession|NetworkPipelineTests/testNetworkClientRefreshAfterCloseFailsBeforeTouchingAuthSession'
```

Expected: pass.

- [ ] **Step 4: Commit Task 4**

Run:

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift \
  Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "fix: fail fast when ios network client is closed"
```

## Task 5: Add In-Flight URLSession Cancellation Coverage

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add the red in-flight cancellation test**

Insert this test near the lifecycle tests:

```swift
    func testNetworkClientCloseCancelsInFlightOwnedURLSessionRequest() async throws {
        ClientCloseCancellableURLProtocol.state.reset()
        let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
            configuration.protocolClasses = [ClientCloseCancellableURLProtocol.self]
        }
        let client = NetworkClient(
            environment: try makeTestEnvironment(),
            authSession: nil,
            deviceInfo: makeTestDeviceInfo(),
            managedSession: managedSession,
            sessionOwnership: .owned
        )
        let endpoint = Endpoint<Data>(
            destination: .mavio(path: try MavioPath.dynamic("/client-close-cancel"), auth: .none),
            method: .get,
            responseDecoder: .rawData
        )

        let requestTask = Task {
            try await client.send(endpoint)
        }
        XCTAssertTrue(
            ClientCloseCancellableURLProtocol.state.waitUntilStarted(timeout: 2.0),
            "Expected URLProtocol to start loading before close"
        )

        client.close()

        do {
            _ = try await requestTask.value
            XCTFail("Expected in-flight request to be cancelled by client close")
        } catch {
            XCTAssertTrue(
                ClientCloseCancellableURLProtocol.state.waitUntilStopped(timeout: 2.0),
                "Expected URLSession invalidation to stop the URLProtocol load"
            )
        }
    }
```

Add this helper near the other URLProtocol test doubles:

```swift
private final class ClientCloseCancellableURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private let startedSemaphore = DispatchSemaphore(value: 0)
    private let stoppedSemaphore = DispatchSemaphore(value: 0)
    private var started = false
    private var stopped = false

    func reset() {
        lock.withLock {
            started = false
            stopped = false
        }
    }

    func recordStarted() {
        let shouldSignal = lock.withLock {
            let shouldSignal = !started
            started = true
            return shouldSignal
        }
        if shouldSignal {
            startedSemaphore.signal()
        }
    }

    func recordStopped() {
        let shouldSignal = lock.withLock {
            let shouldSignal = !stopped
            stopped = true
            return shouldSignal
        }
        if shouldSignal {
            stoppedSemaphore.signal()
        }
    }

    func waitUntilStarted(timeout: TimeInterval) -> Bool {
        if lock.withLock({ started }) {
            return true
        }
        return startedSemaphore.wait(timeout: .now() + timeout) == .success
    }

    func waitUntilStopped(timeout: TimeInterval) -> Bool {
        if lock.withLock({ stopped }) {
            return true
        }
        return stoppedSemaphore.wait(timeout: .now() + timeout) == .success
    }
}

private final class ClientCloseCancellableURLProtocol: URLProtocol {
    static let state = ClientCloseCancellableURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.path == "/client-close-cancel"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.state.recordStarted()
    }

    override func stopLoading() {
        Self.state.recordStopped()
    }
}
```

- [ ] **Step 2: Run the in-flight cancellation test**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsInFlightOwnedURLSessionRequest
```

Expected: pass after Task 2, because owned `close()` calls `invalidateAndCancel()`. If it fails, inspect whether `close()` is wired to `.owned` and whether `URLSessionNetworkSession.makeCustomSession` preserved `protocolClasses`.

- [ ] **Step 3: Commit Task 5**

Run:

```bash
git add Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "test: cover ios client close cancelling inflight request"
```

## Task 6: Preserve Public Consumer Compile Behavior

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Extend the managed-session public probe**

In `testEndpointModelPublicSurfaceCompilesForOrdinaryConsumer`, replace the managed-session probe body with:

```swift
        let managedSessionProbe = """
        import Foundation
        import MavioNetwork

        let managedSession = URLSessionNetworkSession.makeCustomSession()
        let borrowedClient = NetworkClient(
            environment: try NetworkEnvironment(
                baseURL: URL(string: "https://api.mavio.test")!,
                isDebug: false
            ),
            authSession: nil,
            deviceInfo: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "Mac",
                appPlatformVersion: "14.0"
            ),
            managedSession: managedSession
        )
        let ownedClient = NetworkClient(
            environment: try NetworkEnvironment(
                baseURL: URL(string: "https://api.mavio.test")!,
                isDebug: false
            ),
            authSession: nil,
            deviceInfo: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "Mac",
                appPlatformVersion: "14.0"
            ),
            managedSession: managedSession,
            sessionOwnership: .owned
        )
        borrowedClient.close()
        ownedClient.close()
        """
```

- [ ] **Step 2: Run the public surface probe**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testEndpointModelPublicSurfaceCompilesForOrdinaryConsumer
```

Expected: pass.

- [ ] **Step 3: Commit Task 6**

Run:

```bash
git add Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift
git commit -m "test: cover public ios client lifecycle surface"
```

## Task 7: Update The Local Issue And Run Full Verification

**Files:**
- Modify: `docs/superpowers/issues/2026-06-29-ios-networkclient-owned-session-lifecycle-deferred.md`

- [ ] **Step 1: Update the issue status and acceptance criteria**

Replace the issue body with:

```markdown
# iOS NetworkClient Owned Session Lifecycle

Status: planned

## Parent

Review: 2026-06-29 Claude fourth-round verification and C8 follow-up.

## Spec and Plan

- Spec: `docs/superpowers/specs/2026-06-29-ios-networkclient-owned-session-lifecycle-design.md`
- Plan: `docs/superpowers/plans/2026-06-29-ios-networkclient-owned-session-lifecycle.md`

## What to build

Add deterministic owned-session lifecycle semantics to iOS `NetworkClient`.
The accepted design adds `NetworkClient.close()`, `NetworkClientSessionOwnership`, and shared close state across `NetworkClient` struct copies.

## Acceptance criteria

- [ ] `NetworkClient(... sessionConfiguration:)` owns its managed session and invalidates it on `close()`.
- [ ] `NetworkClient(... managedSession:)` defaults to borrowed ownership and does not invalidate the supplied session on `close()`.
- [ ] `NetworkClient(... managedSession:, sessionOwnership: .owned)` invalidates the supplied session on `close()`.
- [ ] `close()` is synchronous, non-throwing, idempotent, and safe under concurrent calls.
- [ ] Closing one struct copy closes the shared lifecycle observed by all copies.
- [ ] New sends after close fail with `NetworkError.invalidRequest(reason: "Network client is closed.")` before auth or transport work.
- [ ] In-flight owned URLSession requests are cancelled by `close()`.
- [ ] Upload timeout profile sessions remain managed by `EndpointPipeline` and are not coupled to client lifecycle.

## Out of Scope

- URL, host, path, and base URL input-defense changes.
- iOS/Android connectivity timeout semantic alignment.
- App-level `MavioAPIClient.shared` teardown API.
```

- [ ] **Step 2: Run focused lifecycle tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testNetworkClientOwnedManagedSessionCloseInvalidatesOnce|NetworkPipelineTests/testNetworkClientBorrowedManagedSessionCloseDoesNotInvalidateExternalSession|NetworkPipelineTests/testNetworkClientCloseStateIsSharedAcrossStructCopies|NetworkPipelineTests/testNetworkClientConcurrentCloseInvalidatesOwnedSessionOnce|NetworkPipelineTests/testNetworkClientSendAfterCloseFailsBeforeTouchingNetworkSession|NetworkPipelineTests/testNetworkClientRefreshAfterCloseFailsBeforeTouchingAuthSession|NetworkPipelineTests/testNetworkClientCloseCancelsInFlightOwnedURLSessionRequest|EndpointModelTests/testEndpointModelPublicSurfaceCompilesForOrdinaryConsumer'
```

Expected: pass.

- [ ] **Step 3: Run package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: pass.

- [ ] **Step 4: Run strict concurrency package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors
```

Expected: pass.

- [ ] **Step 5: Commit verification metadata**

Run:

```bash
git add docs/superpowers/issues/2026-06-29-ios-networkclient-owned-session-lifecycle-deferred.md
git commit -m "docs: track ios network client lifecycle issue"
```

## Self-Review

- Spec coverage: Tasks 1-2 cover ownership API and idempotent shared close. Tasks 3-4 cover closed-client error behavior and auth/session fail-fast. Task 5 covers in-flight URLSession cancellation. Task 6 covers public consumer API compatibility. Task 7 keeps the local issue tracker aligned and runs focused plus full verification.
- Placeholder scan: no deferred implementation markers are present in this plan.
- Type consistency: the plan consistently uses `NetworkClientSessionOwnership`, `.owned`, `.borrowed`, `close()`, `ensureOpen()`, and `NetworkError.invalidRequest(reason: "Network client is closed.")`.
