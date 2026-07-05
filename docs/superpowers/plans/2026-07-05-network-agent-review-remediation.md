# Network Agent Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the July 5 multi-agent rereview High findings and selected Medium follow-ups while preserving iOS/Android network parity.

**Architecture:** Keep existing public APIs. Fix app-layer auth generation and borrowed auth capability preservation on Android, terminal refresh reporting on iOS, and CI/review-state source-of-truth drift. Then harden diagnostics/cancellation behavior and replace brittle test guardrails where practical.

**Tech Stack:** Swift/XCTest/SwiftPM/Xcode, Kotlin/JVM/coroutines/OkHttp/Gradle, local markdown issue tracker.

---

## File Map

- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt` owns Android app token state and generation.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt` verifies Android app auth refresh races.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt` owns Android app dependency construction and borrowed custom auth wrappers.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt` verifies Android app glue behavior.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift` owns iOS request execution and 401 replay flow.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift` verifies iOS pipeline behavior.
- `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt` and `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt` are cross-repo CI pins.
- `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md` and `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md` record current review state.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift` owns iOS diagnostic summaries.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt` owns Android core refresh coordination.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`, and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt` contain the test-quality debt called out by reviewers.

## Task 1: Android Token Generation Rejects Stale Refresh Commits

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Possibly modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt` after Task 3 creates a new iOS root commit.

- [ ] **Step 1: Write the failing test**

Change the existing stale refresh test so the newer token wins:

```kotlin
@Test
fun `stale refresh result does not overwrite newer token write`() = runTest {
    val userCore = UserCore()
    val coordinator = AppAuthSessionCoordinator(userCore = userCore, refreshApi = scriptedRefreshApi("first"))
    val first = async { coordinator.forceRefreshToken() }
    userCore.updateToken("second")
    assertFailsWith<NetworkError.Unauthorized> { first.await() }
    assertEquals("second", userCore.currentAccessToken())
}
```

Use the actual helper names already present in `AppAuthSessionCoordinatorTest.kt`; do not introduce a new fake if an existing one can be adapted.

- [ ] **Step 2: Run RED**

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.stale refresh result does not overwrite newer token write'
```

Expected: FAIL because `sessionGeneration` does not advance on the newer token write and the stale refresh can commit.

- [ ] **Step 3: Implement GREEN**

In `UserCore.kt`, make token mutation advance generation:

```kotlin
state = state.copy(
    token = token,
    sessionGeneration = state.sessionGeneration + 1
)
```

Apply the same generation increment when `updateTokenIfSessionGeneration` successfully commits.

- [ ] **Step 4: Run focused regression**

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest'
```

Expected: PASS.

- [ ] **Step 5: Review and commit**

Request spec/parity and code-quality reviews. If approved:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "fix: reject stale android refresh commits"
```

## Task 2: Android Borrowed Custom Auth Preserves Optional Capabilities

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] **Step 1: Write failing tests**

Add a custom auth session fake implementing `AuthSessionRefreshing`, `AuthSessionCurrentAccessTokenProvider`, and `AuthSessionAccessContextProvider`. Build `MavioAPIClient.Dependencies.production(authSession = fake)` and assert the resulting auth session exposed to `NetworkClient` preserves optional capabilities. If the dependency internals are not directly visible, verify behavior through a `.noRefresh` endpoint that must use the current token without refresh.

```kotlin
assertSame("seed-token", capturedCurrentAccessToken)
assertEquals(expectedAccessContext, capturedAccessContext)
assertEquals(0, fake.refreshCallCount)
```

- [ ] **Step 2: Run RED**

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest'
```

Expected: new optional-capability assertion fails because `BorrowedCustomAuthSessionOwner` narrows the delegate.

- [ ] **Step 3: Implement GREEN**

Change `BorrowedCustomAuthSessionOwner` so it forwards optional interfaces when the delegate supports them:

```kotlin
private class BorrowedCustomAuthSessionOwner(
    private val delegate: AuthSessionRefreshing
) : AuthSessionRefreshing by delegate,
    AuthSessionCurrentAccessTokenProvider,
    AuthSessionAccessContextProvider {

    override suspend fun currentAccessToken(): String? {
        return (delegate as? AuthSessionCurrentAccessTokenProvider)?.currentAccessToken()
    }

    override suspend fun accessContext(): AuthSessionAccessContext? {
        return (delegate as? AuthSessionAccessContextProvider)?.accessContext()
    }
}
```

Use the exact method/property names from `AuthSession.kt`.

- [ ] **Step 4: Run focused regression**

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest'
```

Expected: PASS.

- [ ] **Step 5: Review and commit**

Request spec/parity and code-quality reviews. If approved:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "fix: preserve borrowed android auth capabilities"
```

## Task 3: iOS Reports Terminal Refresh Failure After Replayed 401

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify parent pointer in `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`.

- [ ] **Step 1: Write failing test**

Add an iOS pipeline test for:

1. `503` with `Retry-After` causes one HTTP retry.
2. Retry receives `401`.
3. Force refresh succeeds.
4. Replay receives terminal `401`.
5. Auth terminal refresh failure is reported exactly once.

Assert the terminal report through the existing auth retry handler/test auth session observation helper.

- [ ] **Step 2: Run RED**

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests/testReplayed401ReportsTerminalRefreshFailureWhenRetryBudgetIsExhausted
```

Expected: FAIL because iOS checks retry budget before calling the unauthorized decision path.

- [ ] **Step 3: Implement GREEN**

In `EndpointPipeline.swift`, handle `.unauthorized` reporting before the retry-slot guard. Only block starting another replay after the terminal decision/reporting path has run.

- [ ] **Step 4: Run focused regression**

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter 'NetworkPipelineTests/testReplayed401ReportsTerminalRefreshFailureWhenRetryBudgetIsExhausted|NetworkPipelineTests/testHTTPStatusRetryStopsAfterThreeAttempts'
```

Expected: PASS.

- [ ] **Step 5: Review and commit**

Request spec/parity and code-quality reviews. If approved:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork commit -m "fix: report terminal ios refresh failure after replay"
git -C /Users/leoqin/Developer/Mavio/mavio_ios add Packages/MavioNetwork
git -C /Users/leoqin/Developer/Mavio/mavio_ios commit -m "chore: pin ios terminal refresh reporting"
```

## Task 4: Cross-Repo Pins And Review-State Docs Match Reality

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md`
- Modify: relevant follow-up issue docs if needed.

- [ ] **Step 1: Write/adjust guard expectation**

Run validators first to capture current state:

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: validators may pass because they validate SHA format, not freshness.

- [ ] **Step 2: Update pin files deliberately**

Set iOS `android-ref.txt` to the current Android root behavior commit after Tasks 1-2, and set Android `ios-ref.txt` to the current iOS root behavior commit after Task 3. Avoid infinite ping-pong by documenting that pin-only commits may point to the latest opposite behavior/docs commit rather than recursively to each other.

- [ ] **Step 3: Update docs**

Update README and phase8 so they reference the current pin files as source of truth, list live human blockers, and correct TLS wording:

```markdown
Production certificate/SPKI pinning is not enabled. iOS configures explicit TLS version bounds. Android relies on platform/OkHttp TLS defaults unless a future HITL decision adds explicit connection specs or pinning.
```

- [ ] **Step 4: Verify docs and validators**

```bash
rg -n "251e08|7c775|Blocked by: None|TLS 1.2/1.3 version constraints" /Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review /Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: stale SHA text is gone or marked historical; validators pass.

- [ ] **Step 5: Review and commit**

Request documentation/governance review and CI review. Commit iOS and Android repos separately.

## Task 5: Logging Diagnostics And Direct Refresh Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] **Step 1: Write iOS diagnostic RED test**

Add a test that builds `NetworkError.requestFailed(NSError(domain: "secret-token", code: 7))`, records it through the logger path, and asserts diagnostic text does not contain `secret-token`.

- [ ] **Step 2: Implement iOS diagnostic GREEN**

Whitelist known domains such as `NSURLErrorDomain`, `NSCocoaErrorDomain`, and `POSIXErrorDomain`; otherwise emit `nsErrorDomain=custom` plus numeric code only.

- [ ] **Step 3: Write Android cancellation RED test**

Add a direct `TokenRefreshCoordinator` test where cancellation happens during/after commit and the caller must observe cancellation rather than a token value.

- [ ] **Step 4: Implement Android cancellation GREEN**

After `NonCancellable` commit-drain returns, re-check caller cancellation before returning to direct callers.

- [ ] **Step 5: Verify and commit**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'
```

Commit iOS package/root and Android network/root as needed.

## Task 6: Replace Brittle Test Guardrails Where Practical

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify logger source-string tests only if behavior coverage exists.

- [ ] **Step 1: Replace iOS raw cancellation source guard if feasible**

Attempt a behavior test with a cancellable raw `URLProtocol`/task observer. If Foundation does not reliably expose cancellation for the raw async-bytes path, keep the source guard but reduce it to a single narrow invariant and document why.

- [ ] **Step 2: Replace Android retry source audit**

Prefer end-to-end tests asserting no sleeper call and one request for equality budget cases. Remove exact-source-count audit if behavior tests cover both HTTP and transport paths.

- [ ] **Step 3: Stabilize Android response-body cancellation test**

Remove the source audit for another test's body. Use the behavioral test with a centralized generous timeout and deterministic gates.

- [ ] **Step 4: Verify**

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests/testRawURLSession
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest' --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection'
```

Expected: PASS.

- [ ] **Step 5: Review and commit**

Request test-quality review before committing.

## Task 7: Final Verification And Multi-Agent Review

**Files:**
- Modify: issue files under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`.

- [ ] **Step 1: Update all phase issues**

Mark completed phases with commands, commits, and reviewer outcomes.

- [ ] **Step 2: Run validators**

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh
```

- [ ] **Step 3: Run diff checks**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
```

- [ ] **Step 4: Dispatch final multi-agent review**

Use read-only reviewers for runtime/parity, auth concurrency, CI/docs, logging/security, and test quality. Fix any Critical/High before declaring completion.

- [ ] **Step 5: Commit final records**

Commit issue updates and final pin/doc records in the relevant repos.
