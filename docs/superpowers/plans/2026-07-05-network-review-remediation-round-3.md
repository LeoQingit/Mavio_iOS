# Network Review Remediation Round 3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Fix the July 5 round-3 network review findings without changing URL/host/path/baseURL input-defense behavior.

**Architecture:** Match Android's existing shared retry budget on iOS, add internal auth cleanup generation guards on both platforms, convert fragile Android tests to behavioral/bounded tests, and reconcile tracker metadata. No public APIs are added.

**Tech Stack:** Swift/XCTest/SwiftPM for iOS, Kotlin/coroutines/JUnit/Gradle for Android, local markdown issue tracker.

---

## Files

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-04-gradle-dependency-verification.md`
- Modify: round-3 issue files under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

## Task 1: iOS Shared Retry Budget After 401 Replay

- [x] **Step 1: Update the existing iOS composite retry test to expect Android parity**

In `NetworkPipelineTests.swift`, change `testHTTPRetryAuthReplayAndTransportRetryRemainBounded` expected values:

```swift
XCTAssertEqual(requestCount, 3)
XCTAssertEqual(sleepCount, 1)
XCTAssertEqual(authPolicies, ["reuseIfValid", "reuseIfValid", "forceRefresh"])
XCTAssertEqual(
    authorizationHeaders,
    ["Bearer old-token", "Bearer old-token", "Bearer new-token"]
)
```

- [x] **Step 2: Run RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter testHTTPRetryAuthReplayAndTransportRetryRemainBounded
```

Expected: FAIL because current iOS sends 5 requests and sleeps 3 times.

- [x] **Step 3: Implement shared budget**

In `EndpointPipeline.swift`, change the 401 replay recursive call:

```swift
transportAttempt: transportAttempt + 1,
```

- [x] **Step 4: Run GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter testHTTPRetryAuthReplayAndTransportRetryRemainBounded
```

Expected: PASS.

- [x] **Step 5: Commit**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork commit -m "fix: share ios retry budget across auth replay"
git -C /Users/leoqin/Developer/Mavio/mavio_ios add Packages/MavioNetwork
git -C /Users/leoqin/Developer/Mavio/mavio_ios commit -m "chore: update ios retry budget parity"
```

## Task 2: Dual-Platform Auth Cleanup Generation Guard

- [x] **Step 1: Add iOS RED test**

In `NetworkWiringTests.swift`, add a test near the app auth coordinator refresh tests:

```swift
func testAppAuthSessionCoordinatorRejectsCommitThatRacesAfterRefreshFailureCleanup() async throws {
    let userCore = UserCore.makeTestInstance()
    await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
    let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
        jwtDetail(token: "fresh", expiresAtUnixSeconds: 4_102_444_800)
    }
    let result = try await coordinator.loadRefreshedSession()

    await coordinator.handleRefreshFailure()

    do {
        try await coordinator.commitRefreshedSession(result)
        XCTFail("Expected stale refresh commit")
    } catch {
        XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
    }
    XCTAssertNil(await userCore.currentToken())
}
```

- [x] **Step 2: Add Android RED test**

In `AppAuthSessionCoordinatorTest.kt`, add:

```kotlin
@Test
fun `refresh failure makes previously loaded commit stale`() = runTest {
    val userStore = RecordingUserSessionStore(Token("original", Instant.now().plusSeconds(3600)))
    val coordinator = AppAuthSessionCoordinator(userCore = userStore) {
        jwt("fresh")
    }
    val result = coordinator.loadRefreshedSession()

    coordinator.handleRefreshFailure()

    assertFailsWith<AppAuthSessionCoordinatorError.StaleRefreshCommit> {
        coordinator.commitRefreshedSession(result)
    }
    assertNull(userStore.currentToken())
    assertEquals(0, coordinator.stagedLoadedSessionCountForTesting())
}
```

- [x] **Step 3: Run RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRejectsCommitThatRacesAfterRefreshFailureCleanup CODE_SIGNING_ALLOWED=NO
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest.refresh failure makes previously loaded commit stale'
```

Expected: both fail because cleanup does not invalidate a consumed refresh generation.

- [x] **Step 4: Implement iOS generation guard**

In `AppAuthSessionCoordinator.swift`, replace staged token storage with an entry carrying generation:

```swift
private struct StagedLoadedSession {
    let token: Token
    let generation: UInt64
}

private var stagedLoadedSessions: [UInt64: StagedLoadedSession] = [:]
private var refreshGeneration: UInt64 = 0
```

Stage with the current generation, commit only when the entry generation still equals `refreshGeneration`, and increment `refreshGeneration` in `handleRefreshFailure()` before clearing staged sessions.

- [x] **Step 5: Implement Android generation guard**

In `AppAuthSessionCoordinator.kt`, add:

```kotlin
private data class StagedLoadedSession(
    val token: Token,
    val generation: Long
)
private val stagedLoadedSessions = linkedMapOf<Long, StagedLoadedSession>()
private var refreshGeneration = 0L
```

Stage with the current generation, remove under lock, and re-check generation under lock immediately before `userCore.update(token)`. Increment `refreshGeneration` in `handleRefreshFailure()` before clearing staged sessions.

- [x] **Step 6: Run GREEN**

Run the same focused tests from Step 3. Expected: PASS.

- [x] **Step 7: Commit**

Commit iOS app changes in `/Users/leoqin/Developer/Mavio/mavio_ios`, Android app changes in `/Users/leoqin/Developer/Mavio/mavio_android`.

## Task 3: Android Test Quality Fixes

- [x] **Step 1: Replace source-audit upload guard test with behavior test**

In `NetworkPipelineTest.kt`, replace `upload replay guard is only captured for replayable endpoints` with a runtime test:

```kotlin
@Test
fun `non replay upload file sends original file path without snapshot`() = runTest {
    val uploadFile = Files.createTempFile("mavio-upload-original-", ".bin")
    Files.writeString(uploadFile, "body")
    val transport = RecordingUploadFilePathTransport(response(statusCode = 200))

    try {
        pipeline(transport = transport, retrySleeper = {}, logicalTimeout = 60.seconds).send(
            endpoint(
                method = HttpMethod.Post,
                task = NetworkTask.UploadFile(uploadFile.toString()),
                replayPolicy = EndpointReplayPolicy.None,
                transportRetryPolicy = EndpointTransportRetryPolicy.RetryTransientFailures
            ),
            progress = null
        )

        assertEquals(listOf(uploadFile.toString()), transport.uploadPaths)
    } finally {
        Files.deleteIfExists(uploadFile)
    }
}
```

Add `RecordingUploadFilePathTransport` near existing transport fakes if no equivalent exists.

- [x] **Step 2: Harden close/drain race tests**

In `AppAuthSessionCoordinatorTest.kt`, wrap `drain.await()` with `withTimeout(1.seconds)` and replace raw future waits with a small helper that reports timeout clearly:

```kotlin
val token = withTimeout(1.seconds) {
    refreshFuture.awaitResult()
}
withTimeout(1.seconds) {
    drain.await()
}
```

Use existing coroutine time APIs or add local helpers in the test file only.

- [x] **Step 3: Run focused tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests '*NetworkPipelineTest.non replay upload file sends original file path without snapshot'
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest.close and drain waits for commit that already entered coordinator' --tests '*AppAuthSessionCoordinatorTest.plain close during close and drain does not abandon entered commit'
```

Expected: PASS.

- [x] **Step 4: Commit**

Commit Android nested and Android app test changes separately if they touch different git repositories.

## Task 4: Tracker Cleanup and Final Review

- [x] **Step 1: Mark Gradle dependency verification issue complete**

Update `2026-07-04-gradle-dependency-verification.md`:

```markdown
Status: complete
```

Check all acceptance criteria and add completion notes listing strict verification metadata and validators.

- [x] **Step 2: Mark round-3 issues complete**

Update round-3 issue files with completion notes and verification commands.

- [x] **Step 3: Run final verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'testHTTPRetryAuthReplayAndTransportRetryRemainBounded|testReplaySafeUploadFile|RetryHTTPStatusContractFixtureTests'
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-app-networking:test
ruby Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
git diff --check
```

- [x] **Step 4: Dispatch multi-agent final review**

Use read-only reviewers for iOS runtime, Android runtime/auth, parity, CI/test quality, and security.

- [x] **Step 5: Commit metadata**

Commit issue/plan/spec status updates and any submodule pointer updates.
