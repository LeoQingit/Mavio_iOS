# Network P1 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the confirmed July 7 network P1/P1-risk findings while keeping iOS and Android runtime behavior aligned.

**Architecture:** The lifecycle fixes are narrow close-gate changes with deterministic race tests. CI and coverage fixes tighten existing validators instead of introducing new CI systems. Upload snapshot budgeting adds a small resource-accounting primitive around existing replay snapshot creation without changing endpoint APIs.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/Gradle, Ruby workflow validator, GitHub CLI for branch protection verification.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift` for the iOS post-await close check.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift` for iOS close-race and upload-budget tests.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt` for the Android post-await close check.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt` for Android close-race and upload-budget tests.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`, `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`, and `Mavio/Networking/AppAuthSessionCoordinator.swift` for iOS commit-started close semantics.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt` and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt` for Android commit-started close semantics.
- Modify `Mavio/Domain/UserCore.swift`, `Mavio/Networking/AppAuthSessionCoordinator.swift`, and `MavioTests/NetworkWiringTests.swift` for iOS session invalidation signaling.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`, and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt` for Android session invalidation signaling.
- Modify `.github/workflows/network-unit.yml`, `.github/workflows/network-real-backend.yml`, and `Scripts/validate-network-ci-config.rb` only if current workflow command formatting needs normalization; otherwise validator changes should be in `Scripts/validate-network-ci-config.rb` and its self-tests.
- Create `Scripts/verify-branch-protection.sh` for read-only GitHub branch protection verification.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts` and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt` for Android critical coverage gates.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift` and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt` for replay snapshot budget accounting.
- Modify `Mavio/Requests/GeminiUploadRequests.swift`, `MavioTests/NetworkWiringTests.swift`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`, and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt` for memory-backed upload documentation tests.

---

### Task 1: Token Refresh Helper Close Race

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write the failing iOS test**

Add a test to `NetworkPipelineTests` near the existing `refreshTokenIfNeeded` tests:

```swift
func testRefreshTokenIfNeededDoesNotReturnTokenAfterClientCloseWinsDuringAuthAwait() async throws {
    let auth = BlockingAccessTokenAuthSession(token: "stale-token")
    let client = NetworkClient(
        environment: .default,
        authSession: auth,
        deviceInfo: TestDeviceInfo(),
        networkSession: RecordingNetworkSession()
    )

    let task = Task {
        try await client.refreshTokenIfNeeded()
    }
    await auth.waitUntilEntered()

    client.close()
    await auth.release()

    do {
        _ = try await task.value
        XCTFail("refreshTokenIfNeeded must not return a token after close wins")
    } catch {
        XCTAssertTrue(String(describing: error).contains("closed") || error is CancellationError)
    }
}
```

Add the helper actor in the test file:

```swift
private actor BlockingAccessTokenAuthSession: AuthSessionRefreshing {
    private let token: String
    private var enteredContinuation: CheckedContinuation<Void, Never>?
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var entered = false

    init(token: String) {
        self.token = token
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        entered = true
        enteredContinuation?.resume()
        enteredContinuation = nil
        await withCheckedContinuation { continuation in
            releaseContinuation = continuation
        }
        return AuthSessionAccessToken(accessToken: token)
    }

    func handleRefreshFailureIfNeeded(_ error: TokenRefreshFlightError?) async throws {}

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { continuation in
            enteredContinuation = continuation
        }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}
```

- [ ] **Step 2: Run iOS RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testRefreshTokenIfNeededDoesNotReturnTokenAfterClientCloseWinsDuringAuthAwait
```

Expected: FAIL because `refreshTokenIfNeeded()` returns `"stale-token"` after close.

- [ ] **Step 3: Implement iOS minimal fix**

In `NetworkClient+EndpointPipeline.swift`, change the success path to:

```swift
try Task.checkCancellation()
try ensureOpen()
return refreshResult.accessToken
```

- [ ] **Step 4: Run iOS GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testRefreshTokenIfNeededDoesNotReturnTokenAfterClientCloseWinsDuringAuthAwait
```

Expected: PASS.

- [ ] **Step 5: Write the failing Android test**

Add a test to `NetworkPipelineTest.kt` near other `refreshTokenIfNeeded` tests:

```kotlin
@Test
fun `refreshTokenIfNeeded does not return token after client close wins during auth await`() = runTest {
    val auth = BlockingAccessTokenAuthSession("stale-token")
    val client = client(transport = ScriptedTransport(), authSession = auth)

    val deferred = async { client.refreshTokenIfNeeded() }
    auth.awaitEntered()

    client.close()
    auth.release()

    assertFails {
        deferred.await()
    }
}
```

Add the helper:

```kotlin
private class BlockingAccessTokenAuthSession(
    private val token: String
) : AuthSessionRefreshing {
    private val entered = CompletableDeferred<Unit>()
    private val release = CompletableDeferred<Unit>()

    override suspend fun accessToken(policy: AuthTokenRefreshPolicy): AuthSessionAccessToken {
        entered.complete(Unit)
        release.await()
        return AuthSessionAccessToken(token)
    }

    override suspend fun handleRefreshFailureIfNeeded(error: TokenRefreshFlightError?) = Unit

    suspend fun awaitEntered() {
        entered.await()
    }

    fun release() {
        release.complete(Unit)
    }
}
```

- [ ] **Step 6: Run Android RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.refreshTokenIfNeeded does not return token after client close wins during auth await'
```

Expected: FAIL because the token is returned.

- [ ] **Step 7: Implement Android minimal fix**

In `NetworkClient.kt`, change the success branch to:

```kotlin
val token = session.accessToken(AuthTokenRefreshPolicy.ReuseIfValid).accessToken
ensureOpen()
token
```

- [ ] **Step 8: Run Android GREEN**

Run the same Gradle test command. Expected: PASS.

- [ ] **Step 9: Commit Task 1**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: reject token refresh results after client close"
git commit --only Packages/MavioNetwork -m "chore: update network package for close-safe refresh"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add src/main/kotlin/com/mavio/network/core/NetworkClient.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: reject token refresh results after client close"
git -C /Users/leoqin/Developer/Mavio/mavio_android commit --only mavio-network -m "chore: update network submodule for close-safe refresh"
```

---

### Task 2: Authorized Commit-Started Refresh Survives Close

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

Commit-started means the low-level refresh flight has successfully registered authorization for the specific refresh commit. The window before authorization registration remains pre-commit; close may cancel or discard it.

- [ ] **Step 1: Write the failing iOS app-layer race test**

Add a test to `NetworkWiringTests` that blocks after commit authorization is registered but before app coordinator commit accepts the loaded session:

```swift
func testCommitStartedRefreshCommitsWhenCloseArrivesBeforeAppCommitEntry() async throws {
    let userCore = UserCore()
    await userCore.update(token: Token(token: "original-token", expiresAt: Date().addingTimeInterval(3600)))
    let gate = AsyncGate()
    let coordinator = AppAuthSessionCoordinator(
        userCore: userCore,
        refreshLoader: { Token(token: "fresh-token", expiresAt: Date().addingTimeInterval(3600)) }
    )
    coordinator.beforeCommitRefreshedSessionForTesting = {
        await gate.wait()
    }

    let loaded = try await coordinator.loadRefreshedSession()
    let commitTask = Task {
        try await TokenRefreshCommitAuthorization.$current.withValue(true) {
            try await coordinator.commitRefreshedSession(loaded)
        }
    }

    await coordinator.waitUntilCommitAttemptForTesting()
    coordinator.close()
    await gate.release()

    try await commitTask.value
    let token = await userCore.currentToken()
    XCTAssertEqual(token?.token, "fresh-token")
}
```

If `TokenRefreshCommitAuthorization` does not exist yet, write the test against the intended internal API and verify it fails to compile for the expected reason.

- [ ] **Step 2: Run iOS RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testCommitStartedRefreshCommitsWhenCloseArrivesBeforeAppCommitEntry CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because commit after close is rejected as stale.

- [ ] **Step 3: Implement iOS commit authorization**

Add an internal TaskLocal in the network package:

```swift
enum TokenRefreshCommitAuthorization {
    @TaskLocal static var current: Bool = false
}
```

Wrap the commit call in `TokenRefreshCoordinator.swift` after authorization registration succeeds:

```swift
try flight.beginCommitIfObserved()
didBeginCommit = true
try await TokenRefreshCommitAuthorization.$current.withValue(true) {
    do {
        try await authSession.commitRefreshedSession(result)
    } catch {
        throw TokenRefreshCommitError(underlying: error)
    }
}
```

In `AuthSessionCoordinating.swift`, allow authorized commit-started calls through the close gate:

```swift
public func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
    if !TokenRefreshCommitAuthorization.current {
        try closeState.ensureOpen()
    }
    try await callbacks.commitRefreshedSession(result)
}
```

In `AppAuthSessionCoordinator.swift`, only reject closed commit when no commit authorization is active:

```swift
if lifecycle.isClosed, !TokenRefreshCommitAuthorization.current {
    throw AppAuthSessionCoordinatorError.staleRefreshCommit
}
activeCommitCount += 1
```

- [ ] **Step 4: Run iOS GREEN and regression**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Expected: PASS. Existing close-before-authorization tests must still pass.

- [ ] **Step 5: Write the failing Android app-layer race test**

Add a test to `AppAuthSessionCoordinatorTest.kt` that blocks after commit authorization is registered but before app coordinator commit accepts the loaded session:

```kotlin
@Test
fun `commit-started refresh commits when close arrives before app commit entry`() = runTest {
    val userCore = UserCore()
    userCore.update(token = Token("original-token", Instant.now().plusSeconds(3600)))
    val commitGate = CompletableDeferred<Unit>()
    val commitEntered = CompletableDeferred<Unit>()
    val coordinator = AppAuthSessionCoordinator(
        userCore = userCore,
        beforeCommitRefreshedSessionForTesting = {
            commitEntered.complete(Unit)
            commitGate.await()
        }
    ) {
        jwt("fresh-token")
    }

    val loaded = coordinator.loadRefreshedSession()
    val commit = async {
        withContext(TokenRefreshCommitAuthorization(true)) {
            coordinator.commitRefreshedSession(loaded)
        }
    }
    commitEntered.await()
    coordinator.close()
    commitGate.complete(Unit)

    commit.await()
    assertEquals("fresh-token", userCore.currentToken()?.token)
}
```

- [ ] **Step 6: Run Android RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.commit-started refresh commits when close arrives before app commit entry'
```

Expected: FAIL because closed app coordinator rejects commit.

- [ ] **Step 7: Implement Android commit authorization**

Add a coroutine context element in `TokenRefreshCoordinator.kt`:

```kotlin
internal data class TokenRefreshCommitAuthorization(
    val active: Boolean
) : CoroutineContext.Element {
    companion object Key : CoroutineContext.Key<TokenRefreshCommitAuthorization>
    override val key: CoroutineContext.Key<TokenRefreshCommitAuthorization> = Key
}

internal fun CoroutineContext.isTokenRefreshCommitAuthorized(): Boolean {
    return this[TokenRefreshCommitAuthorization]?.active == true
}
```

Wrap the low-level commit after authorization registration succeeds:

```kotlin
withContext(NonCancellable + CurrentFlightContext(flight) + TokenRefreshCommitAuthorization(true)) {
    try {
        authSession.commitRefreshedSession(result)
    } catch (error: Exception) {
        throw TokenRefreshCommitError(error)
    }
}
```

In `AppAuthSessionCoordinator.commitRefreshedSession`, allow authorized commits:

```kotlin
val commitAuthorized = currentCoroutineContext().isTokenRefreshCommitAuthorized()
lock.withLock {
    if (closed.get() && !commitAuthorized) {
        throw AppAuthSessionCoordinatorError.StaleRefreshCommit()
    }
    activeCommitCount += 1
}
```

- [ ] **Step 8: Run Android GREEN and regression**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.*commit*' :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.*commit*'
```

Expected: PASS.

- [ ] **Step 9: Commit Task 2**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift
git -C Packages/MavioNetwork commit -m "fix: authorize commit-started refresh through close"
git add Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift Packages/MavioNetwork
git commit --only Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift Packages/MavioNetwork -m "fix: allow app refresh commit through close"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: authorize commit-started refresh through close"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-network mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit --only mavio-network mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt -m "fix: allow app refresh commit through close"
```

---

### Task 3: Session Invalidation Signal

**Files:**
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] **Step 1: Write iOS failing signal tests**

Add tests in `NetworkWiringTests`:

```swift
func testTerminalRefreshFailureThatClearsSessionEmitsInvalidationSignalOnce() async throws {
    let userCore = UserCore()
    await userCore.update(token: Token(token: "old", expiresAt: Date().addingTimeInterval(3600)))
    let invalidations = MainActorCounter()
    await userCore.setSessionInvalidationHandler {
        await invalidations.increment()
    }

    let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
        throw NetworkError.unauthorized(nil, data: NetworkError.retainedResponseBody(Data()))
    }

    await coordinator.handleRefreshFailureIfNeeded(nil)

    XCTAssertEqual(await invalidations.value, 1)
}
```

Also add tests for closed coordinator and overlapping failures using the existing `beforeSetLoginVCForTesting` and pending clear hooks.

- [ ] **Step 2: Run iOS RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testTerminalRefreshFailureThatClearsSessionEmitsInvalidationSignalOnce CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `UserCore` has no injectable invalidation handler.

- [ ] **Step 3: Implement iOS signal**

In `UserCore.swift`, add a stored handler:

```swift
private var sessionInvalidationHandler: @MainActor @Sendable () async -> Void = {}

@MainActor
public func setSessionInvalidationHandler(_ handler: @escaping @MainActor @Sendable () async -> Void) {
    sessionInvalidationHandler = handler
}

@MainActor
public func setLoginVC() async {
    await sessionInvalidationHandler()
}
```

Update callers to `await userCore.setLoginVC()` if the method becomes async.

- [ ] **Step 4: Run iOS GREEN**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
```

Expected: PASS.

- [ ] **Step 5: Write Android failing signal tests**

Add tests in `AppAuthSessionCoordinatorTest.kt`:

```kotlin
@Test
fun `terminal refresh failure that clears session emits invalidation signal once`() = runTest {
    val userCore = UserCore()
    userCore.update(token = Token("old", Instant.now().plusSeconds(3600)))
    var invalidations = 0
    userCore.setSessionInvalidationHandler {
        invalidations += 1
    }
    val coordinator = AppAuthSessionCoordinator(userCore = userCore) {
        throw NetworkError.Unauthorized(ByteArray(0))
    }

    coordinator.handleRefreshFailureIfNeeded(null)

    assertEquals(1, invalidations)
}
```

- [ ] **Step 6: Run Android RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.terminal refresh failure that clears session emits invalidation signal once'
```

Expected: FAIL because no handler API exists.

- [ ] **Step 7: Implement Android signal**

In `UserCore.kt`, add:

```kotlin
private var sessionInvalidationHandler: suspend () -> Unit = {}

fun setSessionInvalidationHandler(handler: suspend () -> Unit) {
    sessionInvalidationHandler = handler
}

override suspend fun setLoginVC() {
    sessionInvalidationHandler()
}
```

- [ ] **Step 8: Run Android GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.*refresh failure*'
```

Expected: PASS.

- [ ] **Step 9: Commit Task 3**

```bash
git add Mavio/Domain/UserCore.swift Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift
git commit --only Mavio/Domain/UserCore.swift Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift -m "fix: emit session invalidation signal after terminal refresh failure"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit --only mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt -m "fix: emit session invalidation signal after terminal refresh failure"
```

---

### Task 4: CI Validator and Branch Protection Verification

**Files:**
- Modify: `Scripts/validate-network-ci-config.rb`
- Create: `Scripts/verify-branch-protection.sh`
- Modify: `docs/network-review/README.md`

- [ ] **Step 1: Reproduce validator RED for Android unit**

Run the current negative mutation:

```bash
tmp="$(mktemp -d)"
rsync -a --exclude .git /Users/leoqin/Developer/Mavio/mavio_ios/ "$tmp/mavio_ios/"
ruby -ryaml -e 'p=ARGV[0]; y=YAML.load_file(p); s=y["jobs"]["android-unit"]["steps"].find{|x|x["name"]=="Run Android JVM network tests"}; s["run"]="true\n"; File.write(p,YAML.dump(y))' "$tmp/mavio_ios/.github/workflows/network-unit.yml"
ruby "$tmp/mavio_ios/Scripts/validate-network-ci-config.rb"
```

Expected before fix: PASS incorrectly with `network CI configuration ok`.

- [ ] **Step 2: Reproduce validator RED for real backend**

Run:

```bash
tmp="$(mktemp -d)"
rsync -a --exclude .git /Users/leoqin/Developer/Mavio/mavio_ios/ "$tmp/mavio_ios/"
ruby -ryaml -e 'p=ARGV[0]; y=YAML.load_file(p); s=y["jobs"]["real-backend"]["steps"].find{|x|x["name"]=="Run synchronized real backend tests"}; s["run"]="true\n"; File.write(p,YAML.dump(y))' "$tmp/mavio_ios/.github/workflows/network-real-backend.yml"
ruby "$tmp/mavio_ios/Scripts/validate-network-ci-config.rb"
```

Expected before fix: PASS incorrectly with `network CI configuration ok`.

- [ ] **Step 3: Tighten validator commands**

Change the two calls:

```ruby
assert_required_run_gate(
  unit_run,
  "network-unit.yml",
  "Run Android JVM network tests",
  "Scripts/run-network-unit-tests.sh"
)

assert_required_run_gate(
  real_run,
  "network-real-backend.yml",
  "Run synchronized real backend tests",
  "Scripts/run-cross-platform-network-tests.sh"
)
```

- [ ] **Step 4: Verify validator GREEN and negative failures**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: PASS.

Repeat the two temp-copy mutation commands. Expected: both fail and report the expected command.

- [ ] **Step 5: Add branch protection verification script**

Create `Scripts/verify-branch-protection.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

repos=("LeoQingit/Mavio_iOS" "LeoQingit/Mavio_Android")
required_contexts=(
  "network-unit"
  "network-real-backend"
)

for repo in "${repos[@]}"; do
  protected="$(gh api "repos/${repo}/branches/main" --jq '.protected')"
  if [[ "$protected" != "true" ]]; then
    echo "error: ${repo}/main is not protected" >&2
    exit 1
  fi

  contexts="$(gh api "repos/${repo}/branches/main/protection/required_status_checks" --jq '.contexts[]?' 2>/dev/null || true)"
  for required in "${required_contexts[@]}"; do
    if ! grep -Fxq "$required" <<<"$contexts"; then
      echo "error: ${repo}/main is missing required check ${required}" >&2
      exit 1
    fi
  done
done
```

- [ ] **Step 6: Document branch protection**

In `docs/network-review/README.md`, add a `Required Branch Protection` section that states both `LeoQingit/Mavio_iOS/main` and `LeoQingit/Mavio_Android/main` must be protected, that the required checks must include the network unit gate and synchronized real-backend gate, and that maintainers verify the setting with `Scripts/verify-branch-protection.sh`.

- [ ] **Step 7: Verify branch protection script**

Run:

```bash
Scripts/verify-branch-protection.sh
```

Expected in current remote state: FAIL with `main is not protected`. If credentials permit, apply branch protection with `gh api` and rerun until PASS. If credentials do not permit, leave the failing script and documentation as the durable guard and report the manual GitHub setting required.

- [ ] **Step 8: Commit Task 4**

```bash
git add Scripts/validate-network-ci-config.rb Scripts/verify-branch-protection.sh docs/network-review/README.md
git commit --only Scripts/validate-network-ci-config.rb Scripts/verify-branch-protection.sh docs/network-review/README.md -m "ci: fail closed on network gate configuration"
```

---

### Task 5: Android Critical Coverage Gates

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt`

- [ ] **Step 1: Write Gradle smoke RED**

Update `GradleSmokeTest.kt` to assert the coverage task does not use bundle-level critical rules:

```kotlin
@Test
fun `critical coverage gate is enforced per class`() {
    val source = buildGradleSource()
    val coverageTaskBlock = source.namedTaskBlock("jacocoTestCoverageVerification")

    assertTrue(coverageTaskBlock.contains("""element = "CLASS""""))
    assertFalse(coverageTaskBlock.contains("""element = "BUNDLE""""))
}
```

- [ ] **Step 2: Run Android RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.critical coverage gate is enforced per class'
```

Expected: FAIL because current rules use `BUNDLE`.

- [ ] **Step 3: Implement per-class Jacoco rules**

In `mavio-network/build.gradle.kts`, change the violation rules to:

```kotlin
violationRules {
    rule {
        element = "CLASS"
        includes = criticalNetworkCoverageClassIncludes.map {
            it.removeSuffix(".class").replace('/', '.').removeSuffix("*")
        }
        limit {
            counter = "LINE"
            value = "COVEREDRATIO"
            minimum = BigDecimal("0.70")
        }
    }
    rule {
        element = "CLASS"
        includes = criticalNetworkBranchCoverageClassIncludes.map {
            it.removeSuffix(".class").replace('/', '.')
        }
        limit {
            counter = "BRANCH"
            value = "COVEREDRATIO"
            minimum = BigDecimal("0.50")
        }
    }
}
```

If wildcard conversion does not match generated Kotlin inner classes correctly, replace this with a custom XML verification task that parses `build/reports/jacoco/test/jacocoTestReport.xml` and checks the exact class names. Do not leave bundle aggregation in place.

- [ ] **Step 4: Run coverage GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict --rerun-tasks :mavio-network:test :mavio-network:jacocoTestCoverageVerification
```

Expected: PASS with per-class thresholds that reflect current coverage.

- [ ] **Step 5: Run a negative threshold probe**

Temporarily raise the line threshold to `BigDecimal("0.99")` and run:

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:jacocoTestCoverageVerification
```

Expected: FAIL naming the low-coverage class or XML verification failure. Revert the threshold to the committed value.

- [ ] **Step 6: Commit Task 5**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add build.gradle.kts src/test/kotlin/com/mavio/network/GradleSmokeTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "test: enforce critical coverage per class"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-network
git -C /Users/leoqin/Developer/Mavio/mavio_android commit --only mavio-network -m "test: enforce android critical coverage per class"
```

---

### Task 6: Replay-Safe Upload Snapshot Budget

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write iOS failing budget test**

Add a test near existing `UploadFileReplaySnapshot` tests:

```swift
func testReplaySafeUploadSnapshotBudgetRejectsConcurrentOverBudgetCapture() async throws {
    UploadFileReplaySnapshotBudgetTestHooks.setMaximumInFlightBytesForTesting(8)
    defer { UploadFileReplaySnapshotBudgetTestHooks.reset() }

    let first = try temporaryUploadFile(byteCount: 8)
    let second = try temporaryUploadFile(byteCount: 1)
    await UploadFileReplaySnapshotBudgetTestHooks.reserveForTesting(byteCount: 8)
    defer { UploadFileReplaySnapshotBudgetTestHooks.releaseForTesting(byteCount: 8) }

    let endpoint = replaySafeUploadFileEndpoint(fileURL: second)

    do {
        _ = try await UploadFileReplaySnapshot.make(for: endpoint)
        XCTFail("Expected snapshot budget failure")
    } catch NetworkError.invalidRequest(let reason) {
        XCTAssertTrue(reason.contains("upload replay snapshot budget"))
    }
}
```

- [ ] **Step 2: Run iOS RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadSnapshotBudgetRejectsConcurrentOverBudgetCapture
```

Expected: FAIL because no budget hook or budget failure exists.

- [ ] **Step 3: Implement iOS budget**

Add a small locked budget type:

```swift
private final class UploadFileReplaySnapshotBudget: @unchecked Sendable {
    private let lock = NSLock()
    private var inFlightBytes: UInt64 = 0
    private var maximumBytes: UInt64 = 2 * 1024 * 1024 * 1024

    func reserve(_ byteCount: UInt64) throws -> UploadFileReplaySnapshotBudgetReservation {
        lock.lock()
        defer { lock.unlock() }
        guard byteCount <= maximumBytes, inFlightBytes <= maximumBytes - byteCount else {
            throw NetworkError.invalidRequest(reason: "upload replay snapshot budget exceeded")
        }
        inFlightBytes += byteCount
        return UploadFileReplaySnapshotBudgetReservation(byteCount: byteCount, budget: self)
    }

    fileprivate func release(_ byteCount: UInt64) {
        lock.lock()
        inFlightBytes = inFlightBytes >= byteCount ? inFlightBytes - byteCount : 0
        lock.unlock()
    }
}
```

Store the reservation on `UploadFileReplaySnapshot` and release it from `cleanup()`. Use `defer` to release reservation if copy/fingerprint fails before snapshot construction.

- [ ] **Step 4: Run iOS GREEN and cancellation regression**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadSnapshotBudget
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadFile
```

Expected: PASS.

- [ ] **Step 5: Write Android failing budget test**

Add test near upload replay guard tests:

```kotlin
@Test
fun `replay safe upload snapshot budget rejects concurrent over budget capture`() = runTest {
    UploadFileReplayBudgetTestHooks.setMaximumInFlightBytesForTesting(8)
    try {
        UploadFileReplayBudgetTestHooks.reserveForTesting(8)
        val endpoint = replaySafeUploadFileEndpoint(temporaryUploadFile(byteCount = 1))

        val error = assertFailsWith<NetworkError.InvalidRequest> {
            pipeline().send(endpoint, progress = null)
        }
        assertTrue(error.reason.contains("upload replay snapshot budget"))
    } finally {
        UploadFileReplayBudgetTestHooks.reset()
    }
}
```

- [ ] **Step 6: Run Android RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload snapshot budget rejects concurrent over budget capture'
```

Expected: FAIL because no budget exists.

- [ ] **Step 7: Implement Android budget**

Add a synchronized budget object around `UploadFileReplayGuard.capture`:

```kotlin
private object UploadFileReplayBudget {
    private var inFlightBytes: Long = 0
    private var maximumBytes: Long = 2L * 1024L * 1024L * 1024L

    @Synchronized
    fun reserve(byteCount: Long): Reservation {
        if (byteCount > maximumBytes || inFlightBytes > maximumBytes - byteCount) {
            throw NetworkError.InvalidRequest("upload replay snapshot budget exceeded")
        }
        inFlightBytes += byteCount
        return Reservation(byteCount)
    }

    class Reservation(private val byteCount: Long) : AutoCloseable {
        override fun close() {
            synchronized(UploadFileReplayBudget) {
                inFlightBytes = (inFlightBytes - byteCount).coerceAtLeast(0)
            }
        }
    }
}
```

Store `Reservation` in `UploadFileReplayGuard` and close it from `cleanup()`. Close immediately if capture fails after reservation.

- [ ] **Step 8: Run Android GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*upload snapshot*'
```

Expected: PASS.

- [ ] **Step 9: Commit Task 6**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: bound replay-safe upload snapshot disk usage"
git commit --only Packages/MavioNetwork -m "chore: update network package upload snapshot budget"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: bound replay-safe upload snapshot disk usage"
git -C /Users/leoqin/Developer/Mavio/mavio_android commit --only mavio-network -m "chore: update network submodule upload snapshot budget"
```

---

### Task 7: Memory-Backed Upload Documentation Tests

**Files:**
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`

- [ ] **Step 1: Write iOS documentation test**

Add or tighten a source audit test:

```swift
func testGeminiMemoryBackedUploadDocumentationDirectsLargeFilesToFileBackedOverload() throws {
    let source = try String(contentsOf: appSourceURL("Mavio/Requests/GeminiUploadRequests.swift"))
    let memoryOverloadPrefix = source.components(separatedBy: "public static func directFileUpload(\n        uploadURL: URL,\n        fileData: Data").first ?? ""

    XCTAssertTrue(memoryOverloadPrefix.contains("memory-backed small-payload API"))
    XCTAssertTrue(memoryOverloadPrefix.contains("large uploads should prefer the file-backed overload"))
}
```

- [ ] **Step 2: Run iOS RED or confirm existing coverage**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testGeminiMemoryBackedUploadDocumentationDirectsLargeFilesToFileBackedOverload CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL if wording is missing; PASS if current wording already satisfies the approved no-hard-cap decision.

- [ ] **Step 3: Implement iOS documentation wording when RED fails**

Use this exact doc comment above the `fileData` overload:

```swift
/// Memory-backed small-payload upload API. This overload keeps bytes in process memory.
/// Large Gemini uploads should use the file-backed `directFileUpload(uploadURL:fileURL:)` overload.
```

- [ ] **Step 4: Write Android documentation test**

Add or tighten `GeminiUploadRequestsTest.kt`:

```kotlin
@Test
fun `memory backed upload documentation directs large files to file backed overload`() {
    val source = sourceText("mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt")
    val overloadDocumentation = source.substringBefore("fun directFileUpload(uploadURL: URI, fileData: ByteArray)")

    assertTrue(overloadDocumentation.contains("Memory-backed small-payload upload API"))
    assertTrue(overloadDocumentation.contains("Large Gemini uploads should use the file-backed"))
}
```

- [ ] **Step 5: Run Android RED or confirm existing coverage**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest.memory backed upload documentation directs large files to file backed overload'
```

Expected: FAIL if wording is missing; PASS if current wording already satisfies the approved no-hard-cap decision.

- [ ] **Step 6: Implement Android documentation wording when RED fails**

Use this exact KDoc:

```kotlin
/**
 * Memory-backed small-payload upload API. This overload keeps bytes in process memory.
 * Large Gemini uploads should use the file-backed directFileUpload(uploadURL, filePath) overload.
 */
```

- [ ] **Step 7: Commit Task 7**

```bash
git add Mavio/Requests/GeminiUploadRequests.swift MavioTests/NetworkWiringTests.swift
git commit --only Mavio/Requests/GeminiUploadRequests.swift MavioTests/NetworkWiringTests.swift -m "docs: clarify memory-backed gemini upload limits"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit --only mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt -m "docs: clarify memory-backed gemini upload limits"
```

---

## Final Verification

- [ ] Run iOS package tests touched by lifecycle/upload changes:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

- [ ] Run iOS app wiring tests:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
```

- [ ] Run Android focused tests:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-app-networking:test
```

- [ ] Run validators:

```bash
ruby Scripts/validate-network-ci-config.rb
Scripts/verify-branch-protection.sh
```

The branch protection verification is expected to fail until GitHub remote branch protection is actually enabled.

---

## Plan Self-Review

- Spec coverage: Tasks 1-7 cover all eight design decisions. Decision 8 is intentionally documentation/test-only and covered by Task 7.
- Placeholder scan: no TBD/TODO/fill-in instructions remain.
- Type consistency: snippets use existing domain names where known. Test helper snippets may need small constructor adjustments during implementation based on current dirty worktree signatures; do not change the approved runtime semantics.
