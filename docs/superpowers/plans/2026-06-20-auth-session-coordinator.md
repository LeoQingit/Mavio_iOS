# Auth Session Coordinator Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the token provider boundary with an auth session coordinator that separates refresh loading from session commit, so cancelled refresh flights cannot write token state.

**Architecture:** Introduce `AuthSessionCoordinating` and `AuthSessionRefreshResult` as the package authentication boundary. `TokenRefreshCoordinator` single-flights refresh load plus exactly-once commit after cancellation checks and an active-observer gate; `NetworkClient` uses the already committed refreshed access token. App wiring replaces `AppTokenProvider` with `AppAuthSessionCoordinator`, which loads refresh responses without writing `UserCore` and commits only when explicitly asked by the shared flight.

**Tech Stack:** Swift, Swift Concurrency, Foundation URLSession, XCTest, Swift Package Manager, existing `MavioNetwork` package and Mavio app wiring tests.

---

## File Structure

- Create `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`: public auth session protocol and refresh result model.
- Delete `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenProviding.swift`: old provider protocol removed as a breaking change.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`: use `AuthSessionCoordinating`, `AuthSessionRefreshResult`, and exactly-once commit inside refresh flights.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`: replace stored `tokenProvider` with `authSession` and update initializers.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`: read current tokens from auth session, request refresh results through the coordinator, use the already committed refreshed access token, and route terminal auth failure to `handleRefreshFailure()`.
- Delete `Mavio/Networking/AppTokenProvider.swift` or replace it with `Mavio/Networking/AppAuthSessionCoordinator.swift`: app implementation of the new protocol.
- Modify `Mavio/Networking/NetworkClient.swift`: construct and pass `AppAuthSessionCoordinator`.
- Modify package tests under `Packages/MavioNetwork/Tests/MavioNetworkTests`: migrate spies/helpers to `AuthSessionCoordinating`, add cancellation and commit tests.
- Modify `MavioTests/NetworkWiringTests.swift`: migrate app wiring tests from `AppTokenProvider` to `AppAuthSessionCoordinator`.

---

### Task 1: Package Auth Session API

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Delete: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenProviding.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write the failing source/API test**

Add this test to `EndpointModelTests` near the other public API/source surface tests:

```swift
func testAuthSessionCoordinatorReplacesTokenProvidingSurface() throws {
    let authSessionSource = try packageSource(named: "AuthSessionCoordinating.swift", folder: "Auth")
    XCTAssertTrue(authSessionSource.contains("public protocol AuthSessionCoordinating: Sendable"))
    XCTAssertTrue(authSessionSource.contains("public struct AuthSessionRefreshResult: Sendable, Equatable"))
    XCTAssertTrue(authSessionSource.contains("func loadRefreshedSession() async throws -> AuthSessionRefreshResult"))
    XCTAssertTrue(authSessionSource.contains("func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws"))
    XCTAssertTrue(authSessionSource.contains("func handleRefreshFailure() async"))

    XCTAssertThrowsError(try packageSource(named: "TokenProviding.swift", folder: "Auth")) { error in
        XCTAssertTrue(error is CocoaError || error is NSError)
    }
}
```

If `EndpointModelTests` does not have `packageSource(named:folder:)`, add this private helper at the bottom of the file:

```swift
private func packageSource(named fileName: String, folder: String) throws -> String {
    let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let sourceURL = packageRoot
        .appendingPathComponent("Sources/MavioNetwork")
        .appendingPathComponent(folder)
        .appendingPathComponent(fileName)
    return try String(contentsOf: sourceURL, encoding: .utf8)
}
```

- [ ] **Step 2: Run the test to verify RED**

Run:

```bash
swift test --filter EndpointModelTests/testAuthSessionCoordinatorReplacesTokenProvidingSurface
```

Expected: FAIL because `AuthSessionCoordinating.swift` does not exist and `TokenProviding.swift` still exists.

- [ ] **Step 3: Add the new public auth session API**

Create `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`:

```swift
//  AuthSessionCoordinating.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

/// Coordinates app authentication state for network requests.
///
/// Loading a refreshed session must not persist token state. NetworkClient receives
/// loaded results only after a shared refresh flight commits them after cancellation
/// checks, which prevents cancelled refresh flights from mutating the active app session.
public protocol AuthSessionCoordinating: Sendable {
    func currentAccessToken() async -> String?
    func isAccessTokenNearlyExpired() async -> Bool

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult
    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
    func handleRefreshFailure() async
}

public struct AuthSessionRefreshResult: Sendable, Equatable {
    public let accessToken: String
    public let refreshID: UInt64?

    public init(accessToken: String, refreshID: UInt64? = nil) {
        self.accessToken = accessToken
        self.refreshID = refreshID
    }
}
```

- [ ] **Step 4: Delete the old provider protocol file**

Delete `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenProviding.swift`.

- [ ] **Step 5: Run the source/API test to verify GREEN**

Run:

```bash
swift test --filter EndpointModelTests/testAuthSessionCoordinatorReplacesTokenProvidingSurface
```

Expected: PASS for the source/API test. The full package may not compile yet because production code still references `TokenProviding`; that is handled in the next task.

---

### Task 2: Core Package Migration

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

SwiftPM compiles all production sources before running any filtered test. Because Task 1 intentionally deleted `TokenProviding.swift`, the coordinator and `NetworkClient` production migrations must happen in the same core package task before any filtered package test can reach execution.

- [ ] **Step 1: Write the failing cancellation commit test**

In `TokenRefreshCoordinatorTests`, add this test near `testCancelledFlightDoesNotAcceptLaterWaiterWhenProviderIgnoresCancellationAndSucceeds`:

```swift
func testCancelledNonCooperativeRefreshLoadDoesNotCommitReturnedSession() async throws {
    let refreshStarted = expectation(description: "refresh started")
    let authSession = NonCooperativeCommittingAuthSession(refreshStarted: refreshStarted)
    let coordinator = TokenRefreshCoordinator()
    let scope = TokenRefreshScope()

    let waiter = Task {
        try await coordinator.refresh(using: authSession, scope: scope)
    }
    await fulfillment(of: [refreshStarted], timeout: 1.0)

    waiter.cancel()
    await waitUntilActiveWaiterCountEquals(0, coordinator: coordinator, scope: scope)
    await authSession.releaseRefresh()

    await XCTAssertThrowsCancellationErrorAsync {
        _ = try await waiter.value
    }

    let state = await authSession.state
    XCTAssertEqual(state.loadCallCount, 1)
    XCTAssertEqual(state.commitCallCount, 0)
    XCTAssertEqual(state.currentToken, "old-token")
}
```

Add this test double at the bottom of `TokenRefreshCoordinatorTests`:

```swift
private actor NonCooperativeCommittingAuthSession: AuthSessionCoordinating {
    struct State: Equatable {
        var currentToken: String
        var loadCallCount: Int
        var commitCallCount: Int
        var handleRefreshFailureCallCount: Int
    }

    private var currentTokenValue = "old-token"
    private var loadCallCount = 0
    private var commitCallCount = 0
    private var handleRefreshFailureCallCount = 0
    private var isRefreshReleased = false
    private var refreshReleaseContinuations: [CheckedContinuation<Void, Never>] = []
    private let refreshStarted: XCTestExpectation

    var state: State {
        State(
            currentToken: currentTokenValue,
            loadCallCount: loadCallCount,
            commitCallCount: commitCallCount,
            handleRefreshFailureCallCount: handleRefreshFailureCallCount
        )
    }

    init(refreshStarted: XCTestExpectation) {
        self.refreshStarted = refreshStarted
    }

    func currentAccessToken() async -> String? {
        currentTokenValue
    }

    func isAccessTokenNearlyExpired() async -> Bool {
        false
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        loadCallCount += 1
        refreshStarted.fulfill()
        await waitForRefreshReleaseIgnoringCancellation()
        return AuthSessionRefreshResult(accessToken: "cancelled-flight-token")
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()
        commitCallCount += 1
        currentTokenValue = result.accessToken
    }

    func handleRefreshFailure() async {
        handleRefreshFailureCallCount += 1
    }

    func releaseRefresh() {
        isRefreshReleased = true
        let continuations = refreshReleaseContinuations
        refreshReleaseContinuations.removeAll()
        continuations.forEach { $0.resume() }
    }

    private func waitForRefreshReleaseIgnoringCancellation() async {
        if isRefreshReleased {
            return
        }

        await withCheckedContinuation { continuation in
            if isRefreshReleased {
                continuation.resume()
            } else {
                refreshReleaseContinuations.append(continuation)
            }
        }
    }
}
```

- [ ] **Step 2: Run the test to verify RED**

Run:

```bash
swift test --filter TokenRefreshCoordinatorTests/testCancelledNonCooperativeRefreshLoadDoesNotCommitReturnedSession
```

Expected: compile failure because production sources still reference `TokenProviding`. This is the RED state for the core package migration.

- [ ] **Step 3: Migrate `TokenRefreshCoordinator` to auth sessions**

In `TokenRefreshCoordinator.swift`:

Change the public refresh methods to:

```swift
public func refresh(using authSession: any AuthSessionCoordinating) async throws -> AuthSessionRefreshResult {
    try await refresh(using: authSession, scope: defaultScope)
}

public func refresh(
    using authSession: any AuthSessionCoordinating,
    scope: TokenRefreshScope
) async throws -> AuthSessionRefreshResult {
    do {
        return try await refreshFlight(using: authSession, scope: scope).result
    } catch let error as TokenRefreshFlightError {
        throw error.underlying
    }
}
```

Change `refreshFlight` and `startFlight` parameters from `provider` to `authSession`:

```swift
func refreshFlight(
    using authSession: any AuthSessionCoordinating,
    scope: TokenRefreshScope
) async throws -> TokenRefreshFlightContext
```

```swift
private func startFlight(
    using authSession: any AuthSessionCoordinating,
    scope: TokenRefreshScope
) -> TokenRefreshFlight
```

Change the flight operation to:

```swift
operation: {
    try await Self.loadRefreshedSession(
        using: authSession,
        maxRefreshAttempts: maxRefreshAttempts
    )
}
```

Replace `refreshToken` with:

```swift
private static func loadRefreshedSession(
    using authSession: any AuthSessionCoordinating,
    maxRefreshAttempts: Int
) async throws -> AuthSessionRefreshResult {
    var lastError: Error?

    for _ in 0..<maxRefreshAttempts {
        try Task.checkCancellation()

        do {
            let result = try await authSession.loadRefreshedSession()
            try Task.checkCancellation()
            return result
        } catch let error as CancellationError {
            throw error
        } catch {
            try Task.checkCancellation()

            if error.isNetworkCancellation {
                throw error
            }

            lastError = error
        }
    }

    throw lastError ?? TokenRefreshRetryError.exhaustedWithoutAttempt
}
```

Change `TokenRefreshFlight` task and result types:

```swift
private let task: Task<AuthSessionRefreshResult, Error>
private var waiters: [UInt64: CheckedContinuation<TokenRefreshFlightContext, Error>] = [:]
private var result: Result<AuthSessionRefreshResult, Error>?
```

Change the initializer operation type:

```swift
operation: @escaping @Sendable () async throws -> AuthSessionRefreshResult
```

Change `TokenRefreshFlightContext` to:

```swift
struct TokenRefreshFlightContext {
    let result: AuthSessionRefreshResult
    let flightID: UInt64
    let failureReportGate: TokenRefreshFailureReportGate

    var token: String {
        result.accessToken
    }
}
```

Change `resume` mapping to:

```swift
with: result.map { refreshResult in
    TokenRefreshFlightContext(
        result: refreshResult,
        flightID: id,
        failureReportGate: failureReportGate
    )
}
```

- [ ] **Step 4: Migrate coordinator test doubles**

In `TokenRefreshCoordinatorTests`, rename test doubles from `TokenProviding` to `AuthSessionCoordinating`. For every test double:

```swift
func currentToken() async -> String?
func isTokenNearlyExpired() async -> Bool
func refreshToken() async throws -> String
func onRefreshFailed() async
```

becomes:

```swift
func currentAccessToken() async -> String?
func isAccessTokenNearlyExpired() async -> Bool
func loadRefreshedSession() async throws -> AuthSessionRefreshResult
func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
func handleRefreshFailure() async
```

For existing coordinator tests, `commitRefreshedSession(_:)` should update the test token when the shared flight commits. Concurrent waiter tests should assert one load and one commit per successful flight.

When a test currently expects `try await coordinator.refresh(...) == "new-token"`, change it to:

```swift
let result = try await coordinator.refresh(using: authSession, scope: scope)
XCTAssertEqual(result.accessToken, "new-token")
```

- [ ] **Step 5: Write the failing 401 commit-before-retry test**

In `EndpointAuthPolicyTests`, add this test near `testRefreshableEndpointRetriesWithReturnedRefreshTokenWhenCurrentTokenIsStale`:

```swift
func testRefreshableEndpointCommitsRefreshResultBeforeRetryUsesToken() async throws {
    let authSession = EndpointAuthSessionSpy(loadResult: .success(AuthSessionRefreshResult(accessToken: "new-token")))
    let session = EndpointAuthStubSession { request in
        switch request.value(forHTTPHeaderField: "Authorization") {
        case "Bearer old-token":
            return endpointAuthResponse(
                status: .unauthorized,
                data: #"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.data(using: .utf8)!
            )
        case "Bearer new-token":
            let state = await authSession.state
            XCTAssertEqual(state.currentToken, "new-token")
            XCTAssertEqual(state.commitCallCount, 1)
            return endpointAuthResponse(status: .ok, data: #"{"value":"ok"}"#.data(using: .utf8)!)
        default:
            XCTFail("Unexpected Authorization header")
            return endpointAuthResponse(status: .internalServerError, data: Data())
        }
    }
    let client = makeEndpointAuthClient(authSession: authSession, session: session)

    let response = try await client.send(sampleEndpoint(auth: .refreshable))

    XCTAssertEqual(response, EndpointAuthSampleResponse(value: "ok"))
    let state = await authSession.state
    XCTAssertEqual(state.loadCallCount, 1)
    XCTAssertEqual(state.commitCallCount, 1)
    XCTAssertEqual(state.handleRefreshFailureCallCount, 0)
}
```

Add or migrate `EndpointAuthSessionSpy` in the test helper section:

```swift
private actor EndpointAuthSessionSpy: AuthSessionCoordinating {
    struct State: Equatable {
        var currentToken: String?
        var isNearlyExpired: Bool
        var loadCallCount: Int
        var commitCallCount: Int
        var handleRefreshFailureCallCount: Int
    }

    private var currentTokenValue: String?
    private var isNearlyExpiredValue: Bool
    private var loadCallCount = 0
    private var commitCallCount = 0
    private var handleRefreshFailureCallCount = 0
    private var loadResults: [Result<AuthSessionRefreshResult, Error>]
    private let fallbackLoadResult: Result<AuthSessionRefreshResult, Error>

    var state: State {
        State(
            currentToken: currentTokenValue,
            isNearlyExpired: isNearlyExpiredValue,
            loadCallCount: loadCallCount,
            commitCallCount: commitCallCount,
            handleRefreshFailureCallCount: handleRefreshFailureCallCount
        )
    }

    init(
        currentToken: String? = "old-token",
        isTokenNearlyExpired: Bool = false,
        loadResult: Result<AuthSessionRefreshResult, Error> = .success(AuthSessionRefreshResult(accessToken: "new-token"))
    ) {
        self.currentTokenValue = currentToken
        self.isNearlyExpiredValue = isTokenNearlyExpired
        self.loadResults = []
        self.fallbackLoadResult = loadResult
    }

    init(
        currentToken: String? = "old-token",
        isTokenNearlyExpired: Bool = false,
        loadResults: [Result<AuthSessionRefreshResult, Error>]
    ) {
        precondition(!loadResults.isEmpty)
        self.currentTokenValue = currentToken
        self.isNearlyExpiredValue = isTokenNearlyExpired
        self.loadResults = loadResults
        self.fallbackLoadResult = loadResults[loadResults.count - 1]
    }

    func currentAccessToken() async -> String? {
        currentTokenValue
    }

    func isAccessTokenNearlyExpired() async -> Bool {
        isNearlyExpiredValue
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        loadCallCount += 1
        let result = loadResults.isEmpty ? fallbackLoadResult : loadResults.removeFirst()
        switch result {
        case .success(let refreshResult):
            return refreshResult
        case .failure(let error):
            throw error
        }
    }

    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()
        commitCallCount += 1
        currentTokenValue = result.accessToken
        isNearlyExpiredValue = false
    }

    func handleRefreshFailure() async {
        handleRefreshFailureCallCount += 1
    }
}
```

- [ ] **Step 6: Migrate `NetworkClient` stored auth dependency and initializers**

In `NetworkClient.swift`, replace:

```swift
let tokenProvider: (any TokenProviding)?
```

with:

```swift
let authSession: (any AuthSessionCoordinating)?
```

For every public initializer, replace parameter:

```swift
tokenProvider: (any TokenProviding)?,
```

with:

```swift
authSession: (any AuthSessionCoordinating)?,
```

Replace assignments:

```swift
self.tokenProvider = tokenProvider
```

with:

```swift
self.authSession = authSession
```

Update initializer forwarding calls to pass `authSession: authSession`.

- [ ] **Step 7: Migrate token reads and remove per-waiter refresh commits in the pipeline**

In `NetworkClient+EndpointPipeline.swift`, update `refreshTokenIfNeeded()`:

```swift
@discardableResult
func refreshTokenIfNeeded() async throws -> String {
    try Task.checkCancellation()

    guard let authSession else {
        throw NetworkError.unauthorized(nil, data: NetworkError.retainedResponseBody(Data()))
    }

    let isTokenNearlyExpired = await authSession.isAccessTokenNearlyExpired()
    try Task.checkCancellation()

    if !isTokenNearlyExpired,
       let token = await authSession.currentAccessToken(),
       !token.isEmpty {
        try Task.checkCancellation()
        return token
    }

    let refreshResult = try await refreshCoordinator.refresh(using: authSession, scope: refreshScope)
    try Task.checkCancellation()
    return refreshResult.accessToken
}
```

Update `headers(...)` to read the current token from `authSession`:

```swift
token = await authSession?.currentAccessToken()
```

Update proactive refresh and 401 retry paths so they do not commit per waiter. The coordinator returns an already committed result; the pipeline checks cancellation after the await and then uses the refreshed token.

Update refresh failure calls from `provider.onRefreshFailed()` to `authSession.handleRefreshFailure()` while preserving the existing `TokenRefreshFailureReportGate`.

- [ ] **Step 8: Migrate package test helper factories**

In package tests, change helper parameters and calls:

```swift
provider: any TokenProviding
```

to:

```swift
authSession: any AuthSessionCoordinating
```

Change `NetworkClient(...)` calls from:

```swift
tokenProvider: provider
```

to:

```swift
authSession: authSession
```

For no-auth-session tests, pass `authSession: nil`.

Rename assertions:

```swift
refreshCallCountValue()
onRefreshFailedCallCountValue()
```

to state fields or helper methods that reflect:

```swift
loadCallCount
handleRefreshFailureCallCount
commitCallCount
```

- [ ] **Step 9: Run core package tests to verify GREEN**

Run:

```bash
swift test --filter TokenRefreshCoordinatorTests
swift test --filter EndpointAuthPolicyTests
swift test --filter EndpointPreparationTests
swift test --filter NetworkPipelineTests
```

Expected: all four suites pass.

---

### Task 3: App Auth Session Coordinator and Wiring

**Files:**
- Delete: `Mavio/Networking/AppTokenProvider.swift`
- Create: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write the failing app coordinator behavior tests**

In `NetworkWiringTests`, replace `testAppTokenProviderRefreshSuccessWritesUserCoreToken` with:

```swift
func testAppAuthSessionCoordinatorLoadDoesNotWriteUserCoreUntilCommit() async throws {
    await UserCore.shared.clearSession()
    let coordinator = AppAuthSessionCoordinator {
        Token(token: "fresh-token", expiresAt: Date().addingTimeInterval(3600))
    }

    let refreshResult = try await coordinator.loadRefreshedSession()

    XCTAssertEqual(refreshResult.accessToken, "fresh-token")
    let tokenBeforeCommit = await UserCore.shared.currentToken()
    XCTAssertNil(tokenBeforeCommit)

    await coordinator.commitRefreshedSession(refreshResult)

    let storedToken = await UserCore.shared.currentToken()
    XCTAssertEqual(storedToken?.token, "fresh-token")
    XCTAssertFalse(storedToken?.nearlyExpired() ?? true)
    await UserCore.shared.clearSession()
}
```

Replace `testAppTokenProviderRefreshFailureCanClearSessionAndReturnToLogin` with:

```swift
func testAppAuthSessionCoordinatorRefreshFailureCanClearSessionAndReturnToLogin() async throws {
    await UserCore.shared.update(token: Token(
        token: "expired-token",
        expiresAt: Date().addingTimeInterval(-3600)
    ))
    let coordinator = AppAuthSessionCoordinator {
        throw NetworkError.unauthorized(nil, data: Data())
    }

    do {
        _ = try await coordinator.loadRefreshedSession()
        XCTFail("Expected refresh failure")
    } catch NetworkError.unauthorized {
    } catch {
        XCTFail("Expected unauthorized, got \(error)")
    }

    await coordinator.handleRefreshFailure()
    let currentToken = await UserCore.shared.currentToken()
    XCTAssertNil(currentToken)
    await UserCore.shared.clearSession()
}
```

- [ ] **Step 2: Run app tests to verify RED**

Run the available app test command if a scheme is present:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: FAIL or compile failure because `AppAuthSessionCoordinator` does not exist.

If the scheme/destination is unavailable in this workspace, still proceed with implementation and later report the exact command failure.

- [ ] **Step 3: Implement `AppAuthSessionCoordinator`**

Create `Mavio/Networking/AppAuthSessionCoordinator.swift`:

```swift
import Foundation
import MavioNetwork

public actor AppAuthSessionCoordinator: MavioNetwork.AuthSessionCoordinating {
    private let userCore: UserCore
    private let refreshSessionLoader: @Sendable () async throws -> Token
    private var pendingRefreshToken: Token?

    init(
        userCore: UserCore = .shared,
        refreshSessionLoader: @escaping @Sendable () async throws -> Token
    ) {
        self.userCore = userCore
        self.refreshSessionLoader = refreshSessionLoader
    }

    public func currentAccessToken() async -> String? {
        await userCore.currentToken()?.token
    }

    public func isAccessTokenNearlyExpired() async -> Bool {
        await userCore.isTokenNearlyExpired()
    }

    public func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        let token = try await refreshSessionLoader()
        try Task.checkCancellation()
        pendingRefreshToken = token
        return AuthSessionRefreshResult(accessToken: token.token)
    }

    public func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try Task.checkCancellation()
        guard let token = pendingRefreshToken,
              token.token == result.accessToken else {
            return
        }

        pendingRefreshToken = nil
        await userCore.update(token: token)
    }

    public func handleRefreshFailure() async {
        pendingRefreshToken = nil
        await userCore.clearSession()
        await userCore.setLoginVC()
    }
}

enum TokenRefreshEndpoint {
    static var endpoint: Endpoint<Token> {
        Endpoint(
            destination: .mavio(path: MavioCorePath.refreshToken.mavioPath, auth: .none),
            method: .post,
            responseDecoder: .json()
        )
    }
}
```

- [ ] **Step 4: Delete `AppTokenProvider.swift`**

Delete `Mavio/Networking/AppTokenProvider.swift` after moving `TokenRefreshEndpoint` into `AppAuthSessionCoordinator.swift`.

- [ ] **Step 5: Migrate `MavioAPIClient.Dependencies`**

In `Mavio/Networking/NetworkClient.swift`, update dependencies:

```swift
let authSession: any MavioNetwork.AuthSessionCoordinating
```

Replace initializer parameter:

```swift
tokenProvider: (any MavioNetwork.TokenProviding)? = nil,
```

with:

```swift
authSession: (any MavioNetwork.AuthSessionCoordinating)? = nil,
```

Rename factory:

```swift
private static func makeAppAuthSessionCoordinator(
    environment: MavioNetwork.NetworkEnvironment,
    deviceInfoProvider: any MavioNetwork.DeviceInfoProviding,
    logger: any MavioNetwork.NetworkLogging,
    managedSession: ManagedURLSession
) -> AppAuthSessionCoordinator
```

Its body:

```swift
let refreshClient = MavioNetwork.NetworkClient(
    environment: environment,
    authSession: nil,
    deviceInfo: deviceInfoProvider,
    logger: logger,
    managedSession: managedSession
)

return AppAuthSessionCoordinator {
    try await refreshClient.send(TokenRefreshEndpoint.endpoint)
}
```

Update `makeClient`:

```swift
MavioNetwork.NetworkClient(
    environment: dependencies.environment,
    authSession: dependencies.authSession,
    deviceInfo: dependencies.deviceInfoProvider,
    logger: dependencies.logger,
    managedSession: dependencies.managedSession
)
```

- [ ] **Step 6: Migrate app wiring tests**

In `NetworkWiringTests`, replace type assertions:

```swift
XCTAssertTrue(dependencies.tokenProvider is AppTokenProvider)
XCTAssertTrue(client.tokenProvider is AppTokenProvider)
```

with:

```swift
XCTAssertTrue(dependencies.authSession is AppAuthSessionCoordinator)
XCTAssertTrue(client.authSession is AppAuthSessionCoordinator)
```

Replace custom dependency parameters from `tokenProvider:` to `authSession:`.

Update `RefreshFailureTrackingTokenProvider` to `RefreshFailureTrackingAuthSession` and make it conform to `AuthSessionCoordinating` using the same state model as package spies.

- [ ] **Step 7: Run app wiring tests**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: PASS if the local Xcode scheme and simulator are available. If not available, record the exact error in the final report.

---

### Task 4: Cleanup, Source Probes, and Full Verification

**Files:**
- Modify tests as needed under `Packages/MavioNetwork/Tests/MavioNetworkTests`
- Modify tests as needed under `MavioTests/NetworkWiringTests.swift`
- Modify docs only if the implementation reveals a mismatch in `docs/superpowers/specs/2026-06-20-auth-session-coordinator-design.md`

- [ ] **Step 1: Add a production-source cleanup test**

Add this test to `NetworkPipelineTests` or `EndpointModelTests`:

```swift
func testProductionSourcesNoLongerReferenceTokenProvidingOrAppTokenProvider() throws {
    let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let workspaceRoot = packageRoot
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    let sourceRoots = [
        packageRoot.appendingPathComponent("Sources/MavioNetwork"),
        workspaceRoot.appendingPathComponent("Mavio/Networking")
    ]

    for root in sourceRoots {
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: nil
        )
        while let fileURL = enumerator?.nextObject() as? URL {
            guard fileURL.pathExtension == "swift" else {
                continue
            }
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            XCTAssertFalse(source.contains("TokenProviding"), "Unexpected TokenProviding reference in \(fileURL.path)")
            XCTAssertFalse(source.contains("AppTokenProvider"), "Unexpected AppTokenProvider reference in \(fileURL.path)")
        }
    }
}
```

- [ ] **Step 2: Run source cleanup test to verify RED or GREEN**

Run:

```bash
swift test --filter testProductionSourcesNoLongerReferenceTokenProvidingOrAppTokenProvider
```

Expected before cleanup: FAIL if any production source still references old names. Expected after cleanup: PASS.

- [ ] **Step 3: Search and remove stale references**

Run:

```bash
rg -n "TokenProviding|AppTokenProvider|tokenProvider|refreshToken\\(|onRefreshFailed" Packages/MavioNetwork/Sources Mavio/Networking Packages/MavioNetwork/Tests MavioTests
```

Remove or migrate stale production references. Test references may remain only when asserting old source is gone; prefer updated naming everywhere else.

- [ ] **Step 4: Run full package verification**

Run from `Packages/MavioNetwork`:

```bash
swift test
RUN_COMPILE_PROBES=1 swift test
```

Expected: both commands pass with 201 or more tests, 0 failures, and 0 skipped tests in the compile-probe run.

- [ ] **Step 5: Run app-level verification**

From workspace root, discover schemes if needed:

```bash
xcodebuild -list
```

Then run the app wiring tests:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: PASS if scheme and simulator are available. If unavailable, capture and report the exact failure.

- [ ] **Step 6: Final review readiness check**

Run:

```bash
rg -n "TokenProviding|AppTokenProvider" Packages/MavioNetwork/Sources Mavio/Networking
rg -n "authSession:" Packages/MavioNetwork/Sources Mavio/Networking | head -40
```

Expected: no old production symbols; new `authSession:` wiring visible in package and app network clients.

---

## Plan Self-Review

- Spec coverage: cancellation-safe refresh commit is covered by Task 2; app coordinator behavior by Task 3; stale source cleanup and verification by Task 4.
- Placeholder scan: no TBD/TODO/fill-in placeholders are present.
- Type consistency: the plan consistently uses `AuthSessionCoordinating`, `AuthSessionRefreshResult`, `authSession`, `loadRefreshedSession`, `commitRefreshedSession`, and `handleRefreshFailure`.
- Scope check: this is a cohesive breaking auth-session boundary change. It is complex but tightly coupled, so it is not split into issue-tracker tickets in this workspace.
- SwiftPM compile correction: Task 2 combines coordinator and `NetworkClient` package migration because filtered tests compile all package sources after Task 1 deletes the old provider protocol.
- Environment note: `/Users/leoqin/Developer/Mavio/mavio_ios` is not a git repository in this workspace, so commit steps are intentionally omitted.
