# Cross-Platform Single-Inflight Network Testing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add cross-platform iOS and Android single-inflight test coverage for token refresh across coordinator, pipeline, app glue, and opt-in real backend scenarios.

**Architecture:** Add deterministic mock-driven tests as the source of truth for exact concurrency assertions, then extend the existing real backend lifecycle tests with a small concurrent protected-request scenario. Keep production code changes minimal; prefer strengthening test helpers and exposing no new public API unless a test reveals an actual missing seam.

**Tech Stack:** Swift XCTest and Swift Package tests, Kotlin/JUnit/coroutines tests, Android instrumentation tests, existing Mavio real backend runner.

---

## File Map

- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
  - Add iOS coordinator parity gaps: separate scopes and completed-flight new-flight behavior.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
  - Add Android completed-flight new-flight parity and strengthen separate-scope assertions if needed.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
  - Add pipeline overlap tests for `refreshTokenIfNeeded`, protected requests, proactive refresh, and 401 replay.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
  - Add Android equivalents for pipeline overlap behavior.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
  - Add app glue racing foreground refresh with protected app requests.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
  - Add app glue single-inflight test for concurrent app refresh callers.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
  - Add iOS real backend concurrent protected-request scenario.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
  - Add shared real backend helper for concurrent protected reads.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt`
  - Call the shared concurrent real backend scenario on Android JVM.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`
  - Call the same concurrent scenario on Android instrumentation.

## Task 1: iOS Coordinator P0 Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [ ] **Step 1: Add failing tests for separate scopes and completed-flight reset**

Add these methods inside `TokenRefreshCoordinatorTests`:

```swift
func testSeparateRefreshScopesDoNotShareFlights() async throws {
    let firstStarted = expectation(description: "first refresh started")
    let secondStarted = expectation(description: "second refresh started")
    let firstProvider = ControlledCoordinatorTokenProvider(
        refreshStarted: firstStarted,
        refreshResult: .success("first-scope-token")
    )
    let secondProvider = ControlledCoordinatorTokenProvider(
        refreshStarted: secondStarted,
        refreshResult: .success("second-scope-token")
    )
    let coordinator = TokenRefreshCoordinator()
    let firstScope = TokenRefreshScope()
    let secondScope = TokenRefreshScope()

    let first = Task {
        try await coordinator.refresh(using: firstProvider, scope: firstScope)
    }
    let second = Task {
        try await coordinator.refresh(using: secondProvider, scope: secondScope)
    }

    await fulfillment(of: [firstStarted, secondStarted], timeout: 1.0)
    await firstProvider.releaseRefresh()
    await secondProvider.releaseRefresh()

    XCTAssertEqual(try await first.value.accessToken, "first-scope-token")
    XCTAssertEqual(try await second.value.accessToken, "second-scope-token")
    XCTAssertEqual(await firstProvider.refreshCallCountValue(), 1)
    XCTAssertEqual(await secondProvider.refreshCallCountValue(), 1)
    XCTAssertEqual(await firstProvider.commitCallCountValue(), 1)
    XCTAssertEqual(await secondProvider.commitCallCountValue(), 1)
}

func testCompletedRefreshFlightIsClearedBeforeLaterCallerStartsNewFlight() async throws {
    let firstStarted = expectation(description: "first refresh started")
    let secondStarted = expectation(description: "second refresh started")
    let provider = ControlledCoordinatorTokenProvider(
        refreshStarted: firstStarted,
        refreshResults: [
            .success("first-token"),
            .success("second-token")
        ]
    )
    let coordinator = TokenRefreshCoordinator()
    let scope = TokenRefreshScope()

    let first = Task {
        try await coordinator.refresh(using: provider, scope: scope)
    }
    await fulfillment(of: [firstStarted], timeout: 1.0)
    await provider.releaseRefresh()
    XCTAssertEqual(try await first.value.accessToken, "first-token")
    XCTAssertEqual(await coordinator.activeWaiterCount(for: scope), 0)

    await provider.setRefreshStarted(secondStarted)
    let second = Task {
        try await coordinator.refresh(using: provider, scope: scope)
    }
    await fulfillment(of: [secondStarted], timeout: 1.0)
    await provider.releaseRefresh()

    XCTAssertEqual(try await second.value.accessToken, "second-token")
    XCTAssertEqual(await provider.refreshCallCountValue(), 2)
    XCTAssertEqual(await provider.commitCallCountValue(), 2)
}
```

If `ControlledCoordinatorTokenProvider` does not yet accept `refreshResults`, extend it with the same queue pattern already used by nearby test doubles:

```swift
private var refreshResults: [Result<String, Error>]
private let fallbackRefreshResult: Result<String, Error>

init(
    refreshStarted: XCTestExpectation? = nil,
    refreshCancelled: XCTestExpectation? = nil,
    refreshResult: Result<String, Error> = .success("new-token"),
    refreshResults: [Result<String, Error>] = []
) {
    self.refreshStarted = refreshStarted
    self.refreshCancelled = refreshCancelled
    self.refreshResults = refreshResults
    self.fallbackRefreshResult = refreshResult
}
```

In `loadRefreshedSession`, choose the next queued result:

```swift
let result = refreshResults.isEmpty ? fallbackRefreshResult : refreshResults.removeFirst()
switch result {
case .success(let token):
    return AuthSessionRefreshResult(accessToken: token)
case .failure(let error):
    throw error
}
```

- [ ] **Step 2: Run tests and verify failure or compile gaps**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests/testSeparateRefreshScopesDoNotShareFlights
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests/testCompletedRefreshFlightIsClearedBeforeLaterCallerStartsNewFlight
```

Expected before helper adjustment: compile failure if the helper lacks queued results or setter support. Expected after helper adjustment: both pass.

- [ ] **Step 3: Run coordinator suite**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Expected: all coordinator tests pass.

- [ ] **Step 4: Commit**

```bash
git add Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift
git commit -m "test: add ios coordinator single inflight parity"
```

## Task 2: Android Coordinator P0 Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] **Step 1: Add completed-flight reset test**

Add this method inside `TokenRefreshCoordinatorTest`:

```kotlin
@Test
fun `completed refresh flight is cleared before later caller starts new flight`() = runTest {
    val loader = BlockingRefreshLoader()
    val coordinator = TokenRefreshCoordinator()
    val scope = TokenRefreshScope()

    val first = async { coordinator.refreshFlight(loader, scope) }
    loader.awaitLoadStarted()
    loader.completeLoad("first-token")
    assertEquals("first-token", first.await().token)
    assertEquals(0, coordinator.activeWaiterCount(scope))

    val second = async { coordinator.refreshFlight(loader, scope) }
    loader.awaitLoadStarted()
    loader.completeLoad("second-token")
    assertEquals("second-token", second.await().token)

    assertEquals(2, loader.loadCount)
    assertEquals(2, loader.commitCount)
}
```

If `BlockingRefreshLoader.completeLoad` cannot be called twice because it uses a single `CompletableDeferred`, replace it with a queued loader for this test:

```kotlin
private class QueuedRefreshLoader(
    private val tokens: ArrayDeque<String>
) : AuthSessionRefreshLoading {
    private val loadCounter = AtomicInteger()
    private val commitCounter = AtomicInteger()
    val loadCount: Int get() = loadCounter.get()
    val commitCount: Int get() = commitCounter.get()

    override suspend fun loadRefreshedSession(): AuthSessionRefreshResult {
        loadCounter.incrementAndGet()
        return AuthSessionRefreshResult(tokens.removeFirst())
    }

    override suspend fun commitRefreshedSession(result: AuthSessionRefreshResult) {
        commitCounter.incrementAndGet()
    }
}
```

Then the test body becomes:

```kotlin
val loader = QueuedRefreshLoader(ArrayDeque(listOf("first-token", "second-token")))
val coordinator = TokenRefreshCoordinator()
val scope = TokenRefreshScope()

assertEquals("first-token", coordinator.refreshFlight(loader, scope).token)
assertEquals("second-token", coordinator.refreshFlight(loader, scope).token)
assertEquals(2, loader.loadCount)
assertEquals(2, loader.commitCount)
```

- [ ] **Step 2: Run Android coordinator tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: all coordinator tests pass.

- [ ] **Step 3: Commit**

```bash
git add mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git commit -m "test: add android coordinator single inflight parity"
```

## Task 3: iOS Pipeline Overlap Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [ ] **Step 1: Add failing test for `refreshTokenIfNeeded` sharing with multiple protected requests**

Add this method inside `EndpointAuthPolicyTests`:

```swift
func testConcurrentRefreshTokenIfNeededAndProtectedRequestsShareOneProactiveRefresh() async throws {
    let callerCount = 4
    let refreshReleaseGate = EndpointAuthAsyncGate()
    let provider = EndpointTokenProviderSpy(
        initialToken: "old-token",
        refreshResult: .success("new-token"),
        isTokenNearlyExpired: true,
        refreshReleaseGate: refreshReleaseGate
    )
    let session = EndpointAuthStubSession { request in
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer new-token")
        return endpointAuthResponse(status: .ok, data: #"{"value":"ok"}"#.data(using: .utf8)!)
    }
    let coordinator = TokenRefreshCoordinator()
    let refreshScope = TokenRefreshScope()
    let client = makeEndpointAuthClient(
        provider: provider,
        session: session,
        refreshCoordinator: coordinator,
        refreshScope: refreshScope
    )

    async let manualToken = client.refreshTokenIfNeeded()
    let responses = try await withThrowingTaskGroup(of: EndpointAuthSampleResponse.self) { group in
        for _ in 0..<callerCount {
            group.addTask {
                try await client.send(sampleEndpoint(auth: .refreshable))
            }
        }

        await waitUntilEndpointAuthActiveWaiterCount(
            callerCount + 1,
            coordinator: coordinator,
            scope: refreshScope
        )
        await refreshReleaseGate.open()

        var values: [EndpointAuthSampleResponse] = []
        for try await response in group {
            values.append(response)
        }
        return values
    }

    XCTAssertEqual(try await manualToken, "new-token")
    XCTAssertEqual(responses, Array(repeating: EndpointAuthSampleResponse(value: "ok"), count: callerCount))
    XCTAssertEqual(await provider.refreshCallCountValue(), 1)
    XCTAssertEqual(await provider.commitCallCountValue(), 1)
    XCTAssertEqual(await session.authorizationHeaders(), Array(repeating: "Bearer new-token", count: callerCount))
}
```

- [ ] **Step 2: Add failing test for proactive refresh overlapping 401 replay**

Add:

```swift
func testConcurrentProactiveRefreshAndUnauthorizedReplayShareOneRefreshFlight() async throws {
    let refreshGate = EndpointAuthRefreshGate(requiredRequestCount: 2)
    let refreshReleaseGate = EndpointAuthAsyncGate()
    let provider = EndpointTokenProviderSpy(
        initialToken: "old-token",
        refreshResult: .success("new-token"),
        isTokenNearlyExpired: true,
        refreshGate: refreshGate,
        refreshReleaseGate: refreshReleaseGate
    )
    let session = EndpointAuthStubSession { request in
        switch request.value(forHTTPHeaderField: "Authorization") {
        case "Bearer old-token":
            await refreshGate.recordRequest()
            return endpointAuthResponse(
                status: .unauthorized,
                data: #"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.data(using: .utf8)!
            )
        case "Bearer new-token":
            return endpointAuthResponse(status: .ok, data: #"{"value":"ok"}"#.data(using: .utf8)!)
        default:
            XCTFail("Unexpected Authorization header")
            return endpointAuthResponse(status: .internalServerError, data: Data())
        }
    }
    let coordinator = TokenRefreshCoordinator()
    let refreshScope = TokenRefreshScope()
    let client = makeEndpointAuthClient(
        provider: provider,
        session: session,
        refreshCoordinator: coordinator,
        refreshScope: refreshScope
    )

    async let proactive: EndpointAuthSampleResponse = client.send(sampleEndpoint(auth: .refreshable))
    async let replayed: EndpointAuthSampleResponse = client.send(sampleEndpoint(auth: .refreshable))

    await waitUntilEndpointAuthActiveWaiterCount(2, coordinator: coordinator, scope: refreshScope)
    await refreshReleaseGate.open()

    XCTAssertEqual(try await proactive, EndpointAuthSampleResponse(value: "ok"))
    XCTAssertEqual(try await replayed, EndpointAuthSampleResponse(value: "ok"))
    XCTAssertEqual(await provider.refreshCallCountValue(), 1)
    XCTAssertEqual(await provider.commitCallCountValue(), 1)
}
```

- [ ] **Step 3: Run targeted iOS pipeline tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testConcurrentRefreshTokenIfNeededAndProtectedRequestsShareOneProactiveRefresh
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testConcurrentProactiveRefreshAndUnauthorizedReplayShareOneRefreshFlight
```

Expected: pass after any helper compile fixes.

- [ ] **Step 4: Run broader auth policy tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests
```

Expected: all auth policy tests pass.

- [ ] **Step 5: Commit**

```bash
git add Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
git commit -m "test: cover ios pipeline single inflight overlaps"
```

## Task 4: Android Pipeline Overlap Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Add Android equivalent for refreshTokenIfNeeded plus protected requests**

Add a test inside `NetworkPipelineTest`. Use existing `client`, `endpoint`, `ScriptedAuthSession`, and `ScriptedTransport` helpers. If the current helper cannot gate refresh, add a small local helper near other auth-session test doubles:

```kotlin
private class GatedScriptedAuthSession(
    private var currentToken: String = "old-token",
    private val refreshedToken: String = "new-token",
    private val releaseRefresh: CompletableDeferred<Unit>
) : AuthSessionCurrentAccessTokenProvider {
    val policies = mutableListOf<AuthTokenRefreshPolicy>()
    var refreshCount = 0
    var failureCount = 0

    override suspend fun accessToken(policy: AuthTokenRefreshPolicy): AuthSessionAccessToken {
        policies += policy
        return when (policy) {
            AuthTokenRefreshPolicy.ReuseIfValid -> {
                refreshCount += 1
                releaseRefresh.await()
                currentToken = refreshedToken
                AuthSessionAccessToken.Refreshed(AuthSessionRefreshResult(refreshedToken))
            }
            AuthTokenRefreshPolicy.ForceRefresh -> {
                refreshCount += 1
                releaseRefresh.await()
                currentToken = refreshedToken
                AuthSessionAccessToken.Refreshed(AuthSessionRefreshResult(refreshedToken))
            }
        }
    }

    override suspend fun currentAccessTokenContext() =
        com.mavio.network.auth.AuthSessionAccessContext(
            token = AuthSessionAccessToken.Current(currentToken),
            failureReportGate = null
        )

    override suspend fun handleRefreshFailure() {
        failureCount += 1
    }
}
```

Then add:

```kotlin
@Test
fun `refreshTokenIfNeeded and protected requests share one proactive refresh`() = runTest {
    val releaseRefresh = CompletableDeferred<Unit>()
    val auth = GatedScriptedAuthSession(releaseRefresh = releaseRefresh)
    val transport = ScriptedTransport(
        response(statusCode = 200, body = """{"value":"ok"}""".encodeToByteArray()),
        response(statusCode = 200, body = """{"value":"ok"}""".encodeToByteArray()),
        response(statusCode = 200, body = """{"value":"ok"}""".encodeToByteArray())
    )
    val client = client(transport = transport, authSession = auth)

    val token = async { client.refreshTokenIfNeeded() }
    val first = async { client.send(endpoint(auth = MavioAuthPolicy.Refreshable)) }
    val second = async { client.send(endpoint(auth = MavioAuthPolicy.Refreshable)) }

    releaseRefresh.complete(Unit)

    assertEquals("new-token", token.await())
    first.await()
    second.await()
    assertEquals(1, auth.refreshCount)
    assertEquals(0, auth.failureCount)
    assertEquals(2, transport.requests.size)
}
```

- [ ] **Step 2: Add Android equivalent for proactive and 401 replay convergence**

Add:

```kotlin
@Test
fun `proactive refresh and unauthorized replay converge on one refresh flight`() = runTest {
    val releaseRefresh = CompletableDeferred<Unit>()
    val auth = GatedScriptedAuthSession(releaseRefresh = releaseRefresh)
    val transport = ScriptedTransport(
        response(statusCode = 401, body = """{"code":"Unauthorized","detail":null,"msg":"expired"}""".encodeToByteArray()),
        response(statusCode = 401, body = """{"code":"Unauthorized","detail":null,"msg":"expired"}""".encodeToByteArray()),
        response(statusCode = 200, body = """{"value":"ok"}""".encodeToByteArray()),
        response(statusCode = 200, body = """{"value":"ok"}""".encodeToByteArray())
    )
    val client = client(transport = transport, authSession = auth)

    val first = async { client.send(endpoint(auth = MavioAuthPolicy.Refreshable)) }
    val second = async { client.send(endpoint(auth = MavioAuthPolicy.Refreshable)) }

    releaseRefresh.complete(Unit)

    first.await()
    second.await()
    assertEquals(1, auth.refreshCount)
    assertEquals(4, transport.requests.size)
}
```

- [ ] **Step 3: Run Android pipeline tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest
```

Expected: all pipeline tests pass.

- [ ] **Step 4: Commit**

```bash
git add mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git commit -m "test: cover android pipeline single inflight overlaps"
```

## Task 5: iOS App Glue Single-Inflight Test

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Add app coordinator concurrent refresh test**

Add inside `NetworkWiringTests`:

```swift
func testAppAuthSessionCoordinatorConcurrentAppRefreshCallersShareOneLoadedSession() async throws {
    let userCore = UserCore.shared
    await userCore.update(token: Token(
        token: "expired-token",
        expiresAt: Date().addingTimeInterval(-3600)
    ))
    let releaseRefresh = AsyncGate()
    let loadCount = ProtectedCounter()
    let refreshedJWT = jwtDetail(token: "fresh-app-token", expiresAtUnixSeconds: 4_102_444_800)
    let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
        await loadCount.increment()
        await releaseRefresh.wait()
        return refreshedJWT
    }

    do {
        async let first = coordinator.accessToken(policy: .reuseIfValid)
        async let second = coordinator.accessToken(policy: .reuseIfValid)
        async let third = coordinator.accessToken(policy: .forceRefresh)

        await releaseRefresh.open()

        XCTAssertEqual(try await first.accessToken, "fresh-app-token")
        XCTAssertEqual(try await second.accessToken, "fresh-app-token")
        XCTAssertEqual(try await third.accessToken, "fresh-app-token")
        XCTAssertEqual(await loadCount.value, 1)
        XCTAssertEqual(await userCore.currentToken()?.token, "fresh-app-token")
        await userCore.clearSession()
    } catch {
        await userCore.clearSession()
        throw error
    }
}
```

If `AsyncGate` or `ProtectedCounter` is not visible in `NetworkWiringTests`, add file-local helpers:

```swift
private actor ProtectedCounter {
    private(set) var value = 0

    func increment() {
        value += 1
    }
}
```

Use the existing `AsyncGate` implementation if already present in the test target; otherwise add:

```swift
private actor AsyncGate {
    private var isOpen = false
    private var continuations: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation in
            if isOpen {
                continuation.resume()
            } else {
                continuations.append(continuation)
            }
        }
    }

    func open() {
        isOpen = true
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }
}
```

- [ ] **Step 2: Run iOS app wiring test**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorConcurrentAppRefreshCallersShareOneLoadedSession
```

Expected: the targeted test passes.

- [ ] **Step 3: Commit**

```bash
git add MavioTests/NetworkWiringTests.swift
git commit -m "test: cover ios app auth single inflight"
```

## Task 6: Android App Glue Single-Inflight Test

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] **Step 1: Add concurrent app refresh test**

Add:

```kotlin
@Test
fun `concurrent app refresh callers share one loaded session`() = runTest {
    val userCore = UserCore()
    userCore.update(token = Token("expired-token", Instant.now().minusSeconds(60)))
    val releaseRefresh = CompletableDeferred<Unit>()
    var loadCount = 0
    val coordinator = AppAuthSessionCoordinator(userCore = userCore) {
        loadCount += 1
        releaseRefresh.await()
        jwt("fresh-app-token")
    }

    val first = async { coordinator.accessToken(AuthTokenRefreshPolicy.ReuseIfValid) }
    val second = async { coordinator.accessToken(AuthTokenRefreshPolicy.ReuseIfValid) }
    val third = async { coordinator.accessToken(AuthTokenRefreshPolicy.ForceRefresh) }

    releaseRefresh.complete(Unit)

    assertEquals("fresh-app-token", first.await().accessToken)
    assertEquals("fresh-app-token", second.await().accessToken)
    assertEquals("fresh-app-token", third.await().accessToken)
    assertEquals(1, loadCount)
    assertEquals("fresh-app-token", userCore.currentToken()?.token)
}
```

- [ ] **Step 2: Run Android app networking tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

Expected: all app auth coordinator tests pass.

- [ ] **Step 3: Commit**

```bash
git add mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt
git commit -m "test: cover android app auth single inflight"
```

## Task 7: Real Backend Concurrent Protected Requests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`

- [ ] **Step 1: Add iOS real backend concurrent phase**

In `RealBackendLifecycleTests.swift`, after a disposable account has a valid token and before cleanup, add a helper:

```swift
private func assertConcurrentProtectedReadsSucceed(
    client: NetworkClient,
    expectedEmail: String,
    expectedUsername: String
) async throws {
    async let me = client.send(MavioUserAPI.me())
    async let sessions = client.send(MavioAuthAPI.listSessions())
    async let credits = client.send(MavioUserAPI.listCredits())

    let result = try await (me, sessions, credits)
    XCTAssertEqual(result.0.email, expectedEmail)
    XCTAssertEqual(result.0.username, expectedUsername)
    XCTAssertFalse(result.1.isEmpty)
}
```

Call it after the existing refreshed-token user fetch:

```swift
try await assertConcurrentProtectedReadsSucceed(
    client: client,
    expectedEmail: account.email,
    expectedUsername: account.username
)
```

If the credits endpoint model is not `Sendable` or not available in this test file, replace `credits` with `client.send(MavioAuthAPI.listSessions())` using two concurrent session requests plus `me`; keep three concurrent protected calls.

- [ ] **Step 2: Add Android shared real backend helper**

In `RealBackendLifecycle.kt`, add a method to `RealBackendLifecycleRunner`:

```kotlin
private suspend fun assertConcurrentProtectedReads(
    expectedEmail: String,
    expectedUsername: String
) = coroutineScope {
    val me = async { client.send(MavioUserApi.me()) }
    val sessions = async { client.send(MavioAuthApi.listSessions()) }
    val credits = async { client.send(MavioUserApi.listCredits()) }

    val profile = me.await()
    val sessionList = sessions.await()
    credits.await()

    verifyDisposableAccountIdentity(
        profile = profile,
        expectedEmail = expectedEmail,
        expectedUsername = expectedUsername
    )
    if (sessionList.isEmpty()) {
        throw RealBackendLifecycleError.ExpectedAtLeastOneSession
    }
}
```

Add the error:

```kotlin
data object ExpectedAtLeastOneSession : RealBackendLifecycleError("Expected at least one active session after sign-in.")
```

Call the helper after the refreshed-token user fetch:

```kotlin
step(6, "concurrent protected reads", "email=${account.email}") {
    assertConcurrentProtectedReads(
        expectedEmail = account.email,
        expectedUsername = account.username
    )
}
```

Renumber later lifecycle step labels so the reporter remains monotonic, or update the total step count if the runner uses a constant total.

- [ ] **Step 3: Ensure Android JVM and instrumentation call the updated runner**

No new test class should be needed if both Android real backend tests already call `RealBackendLifecycleRunner(...).run()`. Verify the JVM and instrumentation files still compile after the runner signature and step count change.

- [ ] **Step 4: Run real backend phases**

Run from iOS repo:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$PATH"
export MAVIO_ANDROID_REPO_PATH="/Users/leoqin/Developer/Mavio/mavio_android"
export MAVIO_ANDROID_AVD_NAME="Mavio_API_35"
export MAVIO_RUN_REAL_BACKEND_TESTS=1
export MAVIO_TEST_BASE_URL="http://testing.api.mavio.ai:9000"
read -rp "Test username: " MAVIO_TEST_USERNAME
read -rsp "Test password: " MAVIO_TEST_PASSWORD; printf "\n"
export MAVIO_TEST_USERNAME MAVIO_TEST_PASSWORD
export MAVIO_TEST_VERIFICATION_CODE="037941"
Scripts/run-cross-platform-network-tests.sh
```

Expected summary:

```text
preflight                        PASS
iOS CLI smoke                    PASS
Android JVM smoke                PASS
iOS App XCTest                   PASS
Android instrumentation          PASS
```

- [ ] **Step 5: Commit iOS real backend changes**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add MavioTests/RealBackendLifecycleTests.swift
git commit -m "test: add ios real backend concurrent protected reads"
```

- [ ] **Step 6: Commit Android real backend changes**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt \
  mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt \
  mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt
git commit -m "test: add android real backend concurrent protected reads"
```

## Final Verification

- [ ] **Step 1: Run iOS package tests**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork
```

Expected: all package tests pass.

- [ ] **Step 2: Run iOS app targeted network tests**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests
```

Expected: `NetworkWiringTests` pass.

- [ ] **Step 3: Run Android JVM tests**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
./gradlew :mavio-network:test :mavio-app-networking:test
```

Expected: both modules pass.

- [ ] **Step 4: Run cross-platform real backend runner**

Use the command in Task 7 Step 4.

Expected: all cross-platform real backend phases pass.

## Self-Review

Spec coverage:
- Coordinator P0 parity is covered by Tasks 1 and 2.
- Pipeline overlap between manual refresh, proactive refresh, and 401 replay is covered by Tasks 3 and 4.
- App glue foreground/protected request racing is covered by Tasks 5 and 6.
- Real backend concurrent protected reads are covered by Task 7.

Placeholder scan:
- The plan contains no marker tokens or empty implementation steps.
- The one conditional path about response model naming is constrained to use the existing sample response type from `NetworkPipelineTest.kt`.

Type consistency:
- Swift tasks use existing `TokenRefreshCoordinator`, `TokenRefreshScope`, `EndpointTokenProviderSpy`, `EndpointAuthAsyncGate`, and `AppAuthSessionCoordinator`.
- Android tasks use existing `TokenRefreshCoordinator`, `TokenRefreshScope`, `AuthSessionRefreshing`, `AuthSessionCurrentAccessTokenProvider`, `NetworkPipelineTest`, and app-networking test helpers.
