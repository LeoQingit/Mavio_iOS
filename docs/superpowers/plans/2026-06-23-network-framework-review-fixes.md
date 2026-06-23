# Network Framework Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the latest MavioNetwork review findings: auth retry notification gating, `.noRefresh` semantics, strict-concurrency test fixtures, app device-info drift, and brittle pipeline source-shape tests.

**Architecture:** Keep public auth token result shape stable while adding SPI/internal context for retry-only metadata. Preserve existing request pipeline behavior and make narrowly scoped edits with regression tests before implementation.

**Tech Stack:** Swift Package Manager, XCTest, Swift strict concurrency, MavioNetwork package, iOS app wiring tests.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
  - Keep `AuthTokenRefreshPolicy` public cases limited to `.reuseIfValid` and `.forceRefresh`.
  - Add SPI access context carrying token plus optional `TokenRefreshFailureReportGate`.
  - Add SPI contextual-access refinement without adding SPI requirements to the public `AuthSessionRefreshing` protocol.
  - Add SPI current-token access refinement for no-refresh request preparation.
  - Add gated terminal failure reporting overload.
  - Implement context-aware access in `CoordinatedAuthSession`.

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
  - Return retry decisions with `AuthRetryTokenContext` instead of raw `String`.
  - Use SPI current-token access for `.noRefresh`.
  - Gate terminal replay failure notifications.

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
  - Thread `AuthRetryTokenContext?` through replay attempts.
  - Use only the authorization string for request preparation.
  - Delegate terminal refresh failure notification back to `AuthRetryHandler`.

- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift`
  - Update test auth sessions for SPI current-token access.
  - Return refresh context with the real refresh flight gate.
  - Replace static mutable flight dictionary with a locked registry class.

- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
  - Add failing auth regression tests.
  - Keep policy recording switches exhaustive over the two public cases.

- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Harden strict-concurrency test doubles.
  - Remove exactly three brittle pipeline source-shape tests.

- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
  - Update source-shape expectations to assert `AuthTokenRefreshPolicy.currentOnly` is not public.
  - Add an external compile probe proving ordinary public `AuthSessionRefreshing` conformers do not need SPI contextual access.

- Modify `Mavio/Networking/AppDeviceInfoProvider.swift`
  - Remove `UIDevice.current` semantics and keep one immutable non-main-actor construction path.

- Modify `MavioTests/NetworkWiringTests.swift`
  - Update device-info tests so they assert one semantics path and no `UIDevice.current`.

---

### Task 1: Auth Retry Gate And `.noRefresh` Semantics

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing regression tests**

Add these tests to `EndpointAuthPolicyTests`.

```swift
func testConcurrentSharedRefreshReplayUnauthorizedReportsRefreshFailureOnce() async throws {
    let refreshGate = EndpointAuthRefreshGate(requiredRequestCount: 3)
    let provider = EndpointTokenProviderSpy(
        refreshResult: .success("new-token"),
        refreshGate: refreshGate,
        updatesTokenOnRefresh: false
    )
    let expiredBody = #"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.data(using: .utf8)!
    let replayBody = #"{"code":"Unauthorized","detail":null,"msg":"still expired"}"#.data(using: .utf8)!
    let session = EndpointAuthStubSession { request in
        switch request.value(forHTTPHeaderField: "Authorization") {
        case "Bearer old-token":
            await refreshGate.recordRequest()
            return endpointAuthResponse(status: .unauthorized, data: expiredBody)
        case "Bearer new-token":
            return endpointAuthResponse(status: .unauthorized, data: replayBody)
        default:
            XCTFail("Expected old token or refreshed token")
            return endpointAuthResponse(status: .internalServerError, data: Data())
        }
    }
    let client = makeEndpointAuthClient(provider: provider, session: session)

    async let first: Void = {
        do {
            _ = try await client.send(sampleEndpoint(auth: .refreshable))
            XCTFail("Expected unauthorized")
        } catch NetworkError.unauthorized {
        }
    }()
    async let second: Void = {
        do {
            _ = try await client.send(sampleEndpoint(auth: .refreshable))
            XCTFail("Expected unauthorized")
        } catch NetworkError.unauthorized {
        }
    }()
    async let third: Void = {
        do {
            _ = try await client.send(sampleEndpoint(auth: .refreshable))
            XCTFail("Expected unauthorized")
        } catch NetworkError.unauthorized {
        }
    }()

    _ = await (first, second, third)

    let refreshCallCount = await provider.refreshCallCountValue()
    let onRefreshFailedCallCount = await provider.onRefreshFailedCallCountValue()
    let authorizationHeaders = await session.authorizationHeaders()
    XCTAssertEqual(refreshCallCount, 1)
    XCTAssertEqual(onRefreshFailedCallCount, 1)
    XCTAssertEqual(authorizationHeaders.filter { $0 == "Bearer old-token" }.count, 3)
    XCTAssertEqual(authorizationHeaders.filter { $0 == "Bearer new-token" }.count, 3)
}

func testNoRefreshEndpointUsesCurrentTokenOnlyWhenTokenIsNearlyExpired() async throws {
    let provider = EndpointTokenProviderSpy(
        initialToken: "old-token",
        refreshResult: .success("new-token"),
        isTokenNearlyExpired: true
    )
    let session = EndpointAuthStubSession { request in
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer old-token")
        return endpointAuthResponse(status: .ok, data: #"{"value":"ok"}"#.data(using: .utf8)!)
    }
    let client = makeEndpointAuthClient(provider: provider, session: session)

    let response = try await client.send(sampleEndpoint(auth: .noRefresh))

    let refreshCallCount = await provider.refreshCallCountValue()
    let onRefreshFailedCallCount = await provider.onRefreshFailedCallCountValue()
    let authorizationHeaders = await session.authorizationHeaders()
    XCTAssertEqual(response, EndpointAuthSampleResponse(value: "ok"))
    XCTAssertEqual(refreshCallCount, 0)
    XCTAssertEqual(onRefreshFailedCallCount, 0)
    XCTAssertEqual(authorizationHeaders, ["Bearer old-token"])
}
```

- [ ] **Step 2: Run tests and verify failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testConcurrentSharedRefreshReplayUnauthorizedReportsRefreshFailureOnce
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testNoRefreshEndpointUsesCurrentTokenOnlyWhenTokenIsNearlyExpired
```

Expected:

- First test fails with refresh failure callback called more than once, or fails because gate context is not preserved.
- Second test fails with `refreshCallCount == 1` under current `.reuseIfValid` behavior.

- [ ] **Step 3: Add auth access context and SPI current-token access**

In `AuthSessionCoordinating.swift`, change the protocol and policy definitions to this shape. Keep `AuthSessionAccessToken` cases unchanged.

```swift
public protocol AuthSessionRefreshing: Sendable {
    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken
    func handleRefreshFailure() async
}

@_spi(AuthSessionRefreshLoading)
public struct AuthSessionAccessContext: Sendable {
    public let token: AuthSessionAccessToken
    public let failureReportGate: TokenRefreshFailureReportGate?

    public init(
        token: AuthSessionAccessToken,
        failureReportGate: TokenRefreshFailureReportGate?
    ) {
        self.token = token
        self.failureReportGate = failureReportGate
    }

    public var accessToken: String {
        token.accessToken
    }
}

public enum AuthTokenRefreshPolicy: Sendable {
    case reuseIfValid
    case forceRefresh
}
```

Add an SPI refinement protocol and helper. Do not add `accessTokenContext(policy:)` to the public `AuthSessionRefreshing` protocol, because ordinary public conformers must compile without importing SPI.

```swift
@_spi(AuthSessionRefreshLoading)
public protocol AuthSessionAccessContextProviding: AuthSessionRefreshing {
    func accessTokenContext(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessContext
}

@_spi(AuthSessionRefreshLoading)
public protocol AuthSessionCurrentAccessTokenProviding: AuthSessionRefreshing {
    func currentAccessTokenContext() async throws -> AuthSessionAccessContext
}

@_spi(AuthSessionRefreshLoading)
public extension AuthSessionRefreshing {
    func accessTokenContextIfAvailable(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessContext {
        if let contextual = self as? any AuthSessionAccessContextProviding {
            return try await contextual.accessTokenContext(policy: policy)
        }

        AuthSessionAccessContext(
            token: try await accessToken(policy: policy),
            failureReportGate: nil
        )
    }

    func currentAccessTokenContextIfAvailable() async throws -> AuthSessionAccessContext {
        if let contextual = self as? any AuthSessionCurrentAccessTokenProviding {
            return try await contextual.currentAccessTokenContext()
        }
        return AuthSessionAccessContext(token: .current(""), failureReportGate: nil)
    }

    func handleRefreshFailureIfNeeded(for failureReportGate: TokenRefreshFailureReportGate?) async {
        guard let failureReportGate else {
            await handleRefreshFailure()
            return
        }

        guard failureReportGate.markReportedIfNeeded() else {
            return
        }

        await handleRefreshFailure()
    }

    func handleRefreshFailureIfNeeded(for error: TokenRefreshFlightError) async {
        await handleRefreshFailureIfNeeded(for: error.failureReportGate)
    }
}
```

Update `CoordinatedAuthSession` so `accessToken(policy:)` delegates to `accessTokenContext(policy:)`. Make the actor conform to `AuthSessionAccessContextProviding` and `AuthSessionCurrentAccessTokenProviding` in an SPI extension, and return the real gate for refreshes:

```swift
public func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
    try await accessTokenContext(policy: policy).token
}
```

```swift
@_spi(AuthSessionRefreshLoading)
extension CoordinatedAuthSession: AuthSessionAccessContextProviding, AuthSessionCurrentAccessTokenProviding {
    public func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        AuthSessionAccessContext(
            token: .current(await callbacks.currentAccessToken() ?? ""),
            failureReportGate: nil
        )
    }

    public func accessTokenContext(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessContext {
        var currentToken: String?
        switch policy {
        case .reuseIfValid:
            if !(await callbacks.isAccessTokenNearlyExpired()),
               let token = await callbacks.currentAccessToken(),
               !token.isEmpty {
                return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
            }
            currentToken = await callbacks.currentAccessToken()
        case .forceRefresh:
            break
        }

        do {
            let refresh = try await refreshCoordinator.refreshFlight(using: self, scope: refreshScope)
            try Task.checkCancellation()
            return AuthSessionAccessContext(
                token: .refreshed(refresh.result),
                failureReportGate: refresh.failureReportGate
            )
        } catch let error as TokenRefreshFlightError where policy == .reuseIfValid {
            throw AuthSessionReuseRefreshFailure(currentAccessToken: currentToken, refreshError: error)
        }
    }
}
```

- [ ] **Step 4: Update test auth support**

In `TestAuthSessionSupport.swift`, replace the current `accessToken(policy:)` body with a context-aware version:

Make the shared test protocol inherit the SPI refinement:

```swift
protocol TestAuthSession: AnyObject, AuthSessionRefreshing, AuthSessionRefreshLoading, AuthSessionAccessContextProviding, AuthSessionCurrentAccessTokenProviding {
```

```swift
extension TestAuthSession {
    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await accessTokenContext(policy: policy).token
    }

    func currentAccessTokenContext() async throws -> AuthSessionAccessContext {
        AuthSessionAccessContext(token: .current(await currentAccessToken() ?? ""), failureReportGate: nil)
    }

    func accessTokenContext(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessContext {
        switch policy {
        case .reuseIfValid:
            if !(await isAccessTokenNearlyExpired()),
               let token = await currentAccessToken(),
               !token.isEmpty {
                return AuthSessionAccessContext(token: .current(token), failureReportGate: nil)
            }
        case .forceRefresh:
            break
        }

        let currentToken = await currentAccessToken()
        let flight = TestAuthSessionRefreshFlights.flight(for: self)
        do {
            let result = try await flight.coordinator.refreshFlight(using: self, scope: flight.scope)
            return AuthSessionAccessContext(
                token: .refreshed(result.result),
                failureReportGate: result.failureReportGate
            )
        } catch let error as TokenRefreshFlightError where policy == .reuseIfValid {
            throw AuthSessionReuseRefreshFailure(currentAccessToken: currentToken, refreshError: error)
        }
    }
}
```

- [ ] **Step 5: Update retry decision context**

In `AuthRetryHandler.swift`, add:

```swift
struct AuthRetryTokenContext: Sendable {
    let authorizationToken: String
    let refreshFailureReportGate: TokenRefreshFailureReportGate?
}

enum AuthRetryDecision: Sendable {
    case retry(AuthRetryTokenContext)
    case terminalUnauthorized
}
```

Change `.noRefresh` handling in `refreshTokenBestEffortIfNeeded(...)`:

```swift
switch destination {
case .mavio(_, .none):
    return .none
case .mavio(_, .noRefresh):
    let context = try await authSession.currentAccessTokenContextIfAvailable()
    try Task.checkCancellation()
    return .token(context.accessToken)
case .mavio(_, .refreshable):
    break
case .external:
    return .none
}
```

In `retryDecisionAfterUnauthorized(...)`, add a `retryTokenContext: AuthRetryTokenContext?` parameter. For terminal replay failure:

```swift
guard !hasRetriedAfterRefresh, let authSession else {
    if hasRetriedAfterRefresh {
        await reportTerminalRefreshFailureIfNeeded(retryTokenContext)
    }
    return .terminalUnauthorized
}
```

For force refresh success:

```swift
let context = try await authSession.accessTokenContextIfAvailable(policy: .forceRefresh)
return .retry(
    AuthRetryTokenContext(
        authorizationToken: context.accessToken,
        refreshFailureReportGate: context.failureReportGate
    )
)
```

Add:

```swift
func reportTerminalRefreshFailureIfNeeded(_ retryTokenContext: AuthRetryTokenContext?) async {
    await authSession?.handleRefreshFailureIfNeeded(for: retryTokenContext?.refreshFailureReportGate)
}
```

- [ ] **Step 6: Thread retry context through endpoint pipeline**

In `EndpointPipeline.swift`, change the execute signature:

```swift
authorizationTokenOverride: AuthRetryTokenContext?,
```

Use the token string for request preparation:

```swift
authorizationTokenOverride: authorizationTokenOverride?.authorizationToken ?? refreshedToken
```

Pass the context into unauthorized handling:

```swift
let decision = try await authRetryHandler.retryDecisionAfterUnauthorized(
    unauthorizedBody: unauthorizedBody,
    hasRetriedAfterRefresh: hasRetriedAfterRefresh,
    proactiveRefreshFailure: proactiveRefresh.failure,
    retryTokenContext: authorizationTokenOverride
)
```

On retry:

```swift
case .retry(let retryTokenContext):
    return try await execute(
        endpoint,
        progressRelay: progressRelay,
        hasRetriedAfterRefresh: true,
        authorizationTokenOverride: retryTokenContext,
        context: context,
        attempt: attempt + 1
    )
```

For `ResponseBodyLimitExceededHTTPError`, replace direct `authSession.handleRefreshFailure()` with:

```swift
await authRetryHandler.reportTerminalRefreshFailureIfNeeded(authorizationTokenOverride)
```

- [ ] **Step 7: Update policy recording tests**

In `PolicyRecordingAuthSession`, keep switches exhaustive over the public cases only:

Update source-shape tests in `EndpointModelTests` if they assert the enum cases:

```swift
XCTAssertFalse(authSessionSource.contains("case currentOnly"))
XCTAssertTrue(authSessionSource.contains("case reuseIfValid"))
XCTAssertTrue(authSessionSource.contains("case forceRefresh"))
```

Add a compile probe in `testEndpointPublicStoredPropertiesAreImmutableForPackageConsumers` after the managed-session public consumer succeeds. The probe must import only `MavioNetwork` and define an ordinary conformer without SPI:

```swift
let authSessionConformerProbe = """
import Foundation
import MavioNetwork

actor ExternalAuthSession: AuthSessionRefreshing {
    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        .current("token")
    }

    func handleRefreshFailure() async {}
}

let authSession: any AuthSessionRefreshing = ExternalAuthSession()
_ = authSession
"""
try authSessionConformerProbe.write(
    to: sourceDirectory.appendingPathComponent("main.swift"),
    atomically: true,
    encoding: .utf8
)

let authSessionConformerResult = try runSwiftBuild(
    packagePath: temporaryDirectory,
    scratchPath: temporaryDirectory.appendingPathComponent(".build", isDirectory: true)
)

XCTAssertEqual(
    authSessionConformerResult.exitCode,
    0,
    "Expected ordinary public AuthSessionRefreshing conformer to compile without SPI contextual access.\n\(authSessionConformerResult.output)"
)
```

Also add a concurrent terminal body-limit sibling test to cover the exact gated path:

```swift
func testConcurrentSharedRefreshReplayUnauthorizedBodyLimitReportsRefreshFailureOnce() async throws {
    let refreshGate = EndpointAuthRefreshGate(requiredRequestCount: 3)
    let provider = EndpointTokenProviderSpy(
        refreshResult: .success("new-token"),
        refreshGate: refreshGate,
        updatesTokenOnRefresh: false
    )
    let expiredBody = #"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.data(using: .utf8)!
    let replayBody = #"{"code":"Unauthorized","detail":{"reason":"retry"},"msg":"still expired"}"#.data(using: .utf8)!
    XCTAssertGreaterThan(replayBody.count, 20)
    let session = EndpointAuthStubSession { request in
        switch request.value(forHTTPHeaderField: "Authorization") {
        case "Bearer old-token":
            await refreshGate.recordRequest()
            return endpointAuthResponse(status: .unauthorized, data: expiredBody)
        case "Bearer new-token":
            return endpointAuthResponse(status: .unauthorized, data: replayBody)
        default:
            XCTFail("Expected old token or refreshed token")
            return endpointAuthResponse(status: .internalServerError, data: Data())
        }
    }
    let client = makeEndpointAuthClient(provider: provider, session: session)
    let endpoint = Endpoint<EndpointAuthSampleResponse>(
        destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
        method: .get,
        responseBodyLimit: .bytes(20),
        responseDecoder: .json()
    )

    async let first: Void = {
        do {
            _ = try await client.send(endpoint)
            XCTFail("Expected responseTooLarge")
        } catch NetworkError.responseTooLarge {
        }
    }()
    async let second: Void = {
        do {
            _ = try await client.send(endpoint)
            XCTFail("Expected responseTooLarge")
        } catch NetworkError.responseTooLarge {
        }
    }()
    async let third: Void = {
        do {
            _ = try await client.send(endpoint)
            XCTFail("Expected responseTooLarge")
        } catch NetworkError.responseTooLarge {
        }
    }()

    _ = await (first, second, third)

    let refreshCallCount = await provider.refreshCallCountValue()
    let onRefreshFailedCallCount = await provider.onRefreshFailedCallCountValue()
    XCTAssertEqual(refreshCallCount, 1)
    XCTAssertEqual(onRefreshFailedCallCount, 1)
}
```

- [ ] **Step 8: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests
```

Expected: all pass.

- [ ] **Step 9: Commit task**

```bash
git add Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift \
  Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift \
  Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift \
  Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift \
  Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift \
  Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift
git commit -m "fix: preserve auth refresh failure gate across replay"
```

---

### Task 2: Strict-Concurrency Test Fixture Hardening

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Run strict concurrency and capture current failures**

Run:

```bash
swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors
```

Expected before implementation: failures around static mutable test flight state and non-Sendable test doubles.

- [ ] **Step 2: Replace static mutable flight dictionary**

In `TestAuthSessionSupport.swift`, replace:

```swift
enum TestAuthSessionRefreshFlights {
    private static let lock = NSLock()
    private static var flights: [ObjectIdentifier: TestAuthSessionRefreshFlight] = [:]
```

with:

```swift
private final class TestAuthSessionRefreshFlightRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var flights: [ObjectIdentifier: TestAuthSessionRefreshFlight] = [:]

    func configure(
        _ session: any AuthSessionRefreshing,
        coordinator: TokenRefreshCoordinator,
        scope: TokenRefreshScope
    ) {
        let object = session as AnyObject
        lock.withLock {
            flights[ObjectIdentifier(object)] = TestAuthSessionRefreshFlight(
                coordinator: coordinator,
                scope: scope
            )
        }
    }

    func flight(for session: any TestAuthSession) -> TestAuthSessionRefreshFlight {
        let identifier = ObjectIdentifier(session)
        return lock.withLock {
            if let flight = flights[identifier] {
                return flight
            }

            let flight = TestAuthSessionRefreshFlight(
                coordinator: TokenRefreshCoordinator(),
                scope: TokenRefreshScope()
            )
            flights[identifier] = flight
            return flight
        }
    }
}

enum TestAuthSessionRefreshFlights {
    private static let registry = TestAuthSessionRefreshFlightRegistry()
```

Then delegate:

```swift
static func configure(
    _ session: any AuthSessionRefreshing,
    coordinator: TokenRefreshCoordinator,
    scope: TokenRefreshScope
) {
    registry.configure(session, coordinator: coordinator, scope: scope)
}

static func flight(for session: any TestAuthSession) -> TestAuthSessionRefreshFlight {
    registry.flight(for: session)
}
```

- [ ] **Step 3: Mark lock-protected delegate fixtures Sendable**

In `NetworkPipelineTests.swift`, add `@unchecked Sendable` to the classes that strict concurrency reports and that already protect mutable state with `NSLock`.

Expected edits include:

```swift
private final class RecordingAuthChallengeDelegate: NSObject, URLSessionDelegate, URLSessionTaskDelegate, @unchecked Sendable {
```

```swift
private final class InvalidationRecordingDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
```

```swift
private final class CacheForwardingRecordingDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
```

```swift
private final class BodyChunkRecordingDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
```

```swift
private final class DefaultManagedSessionRedirectURLProtocol: URLProtocol, @unchecked Sendable {
```

If the strict command reports additional lock-protected fixtures, update only those exact classes.

- [ ] **Step 4: Re-run strict concurrency**

Run:

```bash
swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors
```

Expected: pass. If a new strict-concurrency error appears, fix only the reported test fixture using the same standard: lock-protected mutable state plus precise `@unchecked Sendable`, no `nonisolated(unsafe)`.

- [ ] **Step 5: Commit task**

```bash
git add Packages/MavioNetwork/Tests/MavioNetworkTests/TestAuthSessionSupport.swift \
  Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "test: harden network fixtures for strict concurrency"
```

---

### Task 3: App Device Info Single Semantics

**Files:**
- Modify: `Mavio/Networking/AppDeviceInfoProvider.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write or update failing app wiring assertions**

In `testAppDeviceInfoProviderCapturesImmutableDeviceValues`, add assertions that the provider no longer has a second `UIDevice.current` path:

```swift
XCTAssertFalse(
    source.contains("UIDevice.current"),
    "AppDeviceInfoProvider must use one non-main-actor device-info semantics path"
)
XCTAssertFalse(
    source.contains("@MainActor"),
    "AppDeviceInfoProvider must not require main actor construction for default app networking dependencies"
)
XCTAssertTrue(
    source.contains("init(bundle: Bundle)"),
    "AppDeviceInfoProvider should keep bundle injection for deterministic tests"
)
```

- [ ] **Step 2: Verify current source drift before implementation**

Run:

```bash
rg -n "UIDevice.current|@MainActor|static func live" Mavio/Networking/AppDeviceInfoProvider.swift
```

Expected before implementation: matches for `UIDevice.current`, `@MainActor`, and `static func live`.

- [ ] **Step 3: Remove UIDevice path**

In `AppDeviceInfoProvider.swift`, remove `import UIKit`.

Replace construction with:

```swift
init() {
    self.init(bundle: .main)
}

init(bundle: Bundle) {
    self.init(
        appId: bundle.bundleIdentifier ?? "com.mavio.tennis",
        appVersion: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
        osName: "iOS",
        osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
        deviceModel: Self.machineIdentifier()
    )
}
```

Delete `@MainActor static func live(...)`.

- [ ] **Step 4: Run app wiring verification**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 5: Commit task**

```bash
git add Mavio/Networking/AppDeviceInfoProvider.swift MavioTests/NetworkWiringTests.swift
git commit -m "fix: unify app device info semantics"
```

---

### Task 4: Remove Brittle Pipeline Shape Tests And Final Verification

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Delete exactly three tests**

Remove only these functions from `NetworkPipelineTests.swift`:

```swift
func testNetworkEventRecorderOwnsLoggingHelpers() throws
func testAuthRetryHandlerDoesNotReplayRequestsDirectly() throws
func testNetworkClientEndpointPipelineExtensionIsThinDelegationLayer() throws
```

Do not remove other source-reading tests that guard security, public API constraints, crash prevention, app wiring, upload behavior, or logging privacy.

- [ ] **Step 2: Verify those tests are gone**

Run:

```bash
rg -n "testNetworkEventRecorderOwnsLoggingHelpers|testAuthRetryHandlerDoesNotReplayRequestsDirectly|testNetworkClientEndpointPipelineExtensionIsThinDelegationLayer" Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
```

Expected: no matches.

- [ ] **Step 3: Run package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all package tests pass.

- [ ] **Step 4: Run strict package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors
```

Expected: all package tests pass with no warnings.

- [ ] **Step 5: Run strict production build**

Run:

```bash
swift build --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency
```

Expected: build succeeds.

- [ ] **Step 6: Run app build-for-testing**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 7: Commit task**

```bash
git add Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "test: remove brittle pipeline shape assertions"
```

---

## Final Review

- [ ] Run `git status --short` in the parent repo and `git -C Packages/MavioNetwork status --short`.
- [ ] Confirm no unrelated files changed.
- [ ] Dispatch final review agents across auth/concurrency/security/network architecture.
- [ ] Fix any review findings that are regressions from this plan.
- [ ] Summarize commits and verification output.
