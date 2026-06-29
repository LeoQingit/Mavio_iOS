# Network Runtime Parity Follow-Up Implementation Plan

> Historical parity batch. Timeout policy assumptions in this plan were superseded by later Android call-timeout and upload-profile work; use `docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md` plus current source/tests as runtime truth.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply the approved iOS/Android runtime parity follow-up decisions without changing URL, host, path, base URL, port, timeout, or redirect-chain policies.

**Architecture:** Keep changes at their existing ownership boundaries: Android auth/session/logging behavior in `mavio-network`, Android app glue in `mavio-app-networking`, iOS upload transport behavior in `Packages/MavioNetwork`, and local issue/plan governance in the iOS root docs. Each runtime behavior is changed test-first, then committed in the repository that owns it; parent repositories get submodule pointer commits where needed.

**Tech Stack:** Swift Package Manager/XCTest for iOS, Kotlin/JVM with Gradle/JUnit/coroutines tests for Android, Git submodules for both network packages, local markdown issue tracker under `docs/superpowers/issues`.

---

## File Structure

- Android network submodule: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`
  - Modify: `src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
  - Modify: `src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
  - Modify: `src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt`
  - Modify: `src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`
  - Test: `src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
  - Test: `src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
  - Test: `src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt`
  - Test: `src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Android root: `/Users/leoqin/Developer/Mavio/mavio_android`
  - Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
  - Test: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
  - Modify: `mavio-network` gitlink after submodule commits
- iOS network submodule: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`
  - Modify: `Sources/MavioNetwork/Session/NetworkSession.swift`
  - Test: `Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- iOS root: `/Users/leoqin/Developer/Mavio/mavio_ios`
  - Modify: `Packages/MavioNetwork` gitlink after iOS network commit
  - Modify: `docs/superpowers/issues/2026-06-26-ios-transient-retry-replay-gate.md`
  - Modify: `docs/superpowers/issues/2026-06-26-ios-redirect-replay-gate.md`
  - Modify: `docs/superpowers/issues/2026-06-26-ios-header-policy-centralization.md`
  - Modify: `docs/superpowers/issues/2026-06-26-ios-mavionetwork-submodule-metadata.md`
  - Modify: `docs/superpowers/issues/2026-06-26-android-okhttp-close-determinism.md`
  - Add to git: `docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md`

Use this Java environment for Android commands:

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
```

### Task 1: Android Network Auth Refresh Discard Removal

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`

- [ ] **Step 1: Write the failing behavior test**

In `TokenRefreshCoordinatorTest.kt`, replace the discard-specific test with this behavior test:

```kotlin
@Test
fun `canceling all waiters after load before commit does not commit loaded refresh`() = runTest {
    val loader = BlockingRefreshLoader()
    val beforeCommit = CompletableDeferred<Unit>()
    val releaseBeforeCommit = CompletableDeferred<Unit>()
    val coordinator = TokenRefreshCoordinator.testing(
        afterPreCommitCancellationCheck = {
            beforeCommit.complete(Unit)
            releaseBeforeCommit.await()
        }
    )
    val scope = TokenRefreshScope()

    val first = async { coordinator.refreshFlight(loader, scope) }
    val second = async { coordinator.refreshFlight(loader, scope) }
    loader.awaitLoadStarted()
    loader.completeLoad("cancelled-token")
    beforeCommit.await()

    first.cancel()
    second.cancel()
    runCurrent()
    releaseBeforeCommit.complete(Unit)

    assertFailsWith<CancellationException> { first.await() }
    assertFailsWith<CancellationException> { second.await() }
    assertEquals(1, loader.loadCount)
    assertEquals(0, loader.commitCount)
    assertEquals(0, loader.discardCount)
}
```

Leave `discardRefreshedSession`, `discardCount`, and `awaitDiscarded()` in the helper for this RED step so the current implementation can still compile and fail on `discardCount`.

- [ ] **Step 2: Run the focused test and verify RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: FAIL because current `TokenRefreshCoordinator` still calls discard after cancellation, making `loader.discardCount` equal `1`.

- [ ] **Step 3: Remove the Android network discard API and call path**

In `AuthSession.kt`, change `AuthSessionRefreshCallbacks`, `AuthSessionRefreshLoading`, and `CoordinatedAuthSession` to remove discard:

```kotlin
data class AuthSessionRefreshCallbacks(
    val currentAccessToken: suspend () -> String?,
    val isAccessTokenNearlyExpired: suspend () -> Boolean,
    val loadRefreshedSession: suspend () -> AuthSessionRefreshResult,
    val commitRefreshedSession: suspend (AuthSessionRefreshResult) -> Unit,
    val handleRefreshFailure: suspend () -> Unit
)
```

```kotlin
interface AuthSessionRefreshLoading {
    suspend fun loadRefreshedSession(): AuthSessionRefreshResult
    suspend fun commitRefreshedSession(result: AuthSessionRefreshResult)
}
```

Remove this method from `CoordinatedAuthSession`:

```kotlin
override suspend fun discardRefreshedSession(result: AuthSessionRefreshResult) {
    callbacks.discardRefreshedSession(result)
}
```

In `TokenRefreshCoordinator.kt`, replace the operation block in `startFlight(...)` with:

```kotlin
operation = {
    val result = loadRefreshedSession(authSession, maxRefreshAttempts)
    currentCoroutineContext().ensureActive()
    afterPreCommitCancellationCheck?.invoke()
    flight.beginCommitIfObserved()
    withContext(NonCancellable) {
        try {
            authSession.commitRefreshedSession(result)
        } catch (error: Throwable) {
            throw TokenRefreshCommitError(error)
        }
    }
    result
},
```

This removes `loadedResult` tracking and the `catch (CancellationException)` discard branch.

- [ ] **Step 4: Remove discard-only test helper state**

In the cancellation test from Step 1, remove the temporary implementation-detail assertion:

```kotlin
assertEquals(0, loader.discardCount)
```

In `BlockingRefreshLoader`, delete:

```kotlin
private val discarded = CompletableDeferred<Unit>()
private val discardCounter = AtomicInteger()
val discardCount: Int
    get() = discardCounter.get()

override suspend fun discardRefreshedSession(result: AuthSessionRefreshResult) {
    discardCounter.incrementAndGet()
    discarded.complete(Unit)
}

suspend fun awaitDiscarded() {
    discarded.await()
}
```

Keep `loadCount`, `commitCount`, and cancellation helpers intact.

- [ ] **Step 5: Run focused Android network auth tests and verify GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: PASS.

- [ ] **Step 6: Commit Android network auth change**

Run from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
git status --short
git add src/main/kotlin/com/mavio/network/auth/AuthSession.kt \
        src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt \
        src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git commit -m "refactor: remove android refresh discard callback"
```

### Task 2: Android App Glue Refresh Discard Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` gitlink

- [ ] **Step 1: Write the failing compile/test update**

In `AppAuthSessionCoordinatorTest.kt`, delete the test named:

```kotlin
fun `discard removes staged refresh session`() = runTest
```

Then run app-networking tests before changing production code. The test suite should fail to compile because app glue still passes and implements `discardRefreshedSession`, but the network callback no longer accepts it after Task 1.

- [ ] **Step 2: Verify RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

Expected: FAIL at compilation with references to `discardRefreshedSession`.

- [ ] **Step 3: Remove app glue discard wiring**

In `AppAuthSessionCoordinator.kt`, remove this callback argument:

```kotlin
discardRefreshedSession = { result ->
    coordinator.get()?.discardRefreshedSession(result)
}
```

Also delete the override:

```kotlin
override suspend fun discardRefreshedSession(result: AuthSessionRefreshResult) {
    val refreshID = result.refreshID ?: return
    mutex.withLock {
        stagedLoadedSessions.remove(refreshID)
    }
}
```

Keep `stagedLoadedSessions` and `commitRefreshedSession` unchanged.

- [ ] **Step 4: Run app-networking tests and verify GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

Expected: PASS.

- [ ] **Step 5: Commit Android root app glue and submodule pointer**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git status --short
git add mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt \
        mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt \
        mavio-network
git commit -m "refactor: align android refresh staging semantics"
```

### Task 3: Android Diagnostic Body Cap Byte Count

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt`

- [ ] **Step 1: Write the failing diagnostic byte-count test**

In `OkHttpTransportTest.kt`, rename and replace the known-content-length diagnostic test:

```kotlin
@Test
fun `diagnostic cap reports actual read bytes instead of known content length`() {
    val oversizedContentLength = Int.MAX_VALUE.toLong() + 1L
    val bodyBytes = ByteArray(RetainedResponseBody.MaxRetainedBodyBytes + 10) { 'x'.code.toByte() }
    val response = Response.Builder()
        .request(Request.Builder().url("https://example.test/unauthorized").build())
        .protocol(Protocol.HTTP_1_1)
        .code(401)
        .message("Unauthorized")
        .body(
            FixedContentLengthResponseBody(
                body = bodyBytes,
                contentLength = oversizedContentLength
            )
        )
        .build()

    val collected = ResponseBodyCollector.collect(
        response = response,
        responseBodyLimit = ResponseBodyLimit.Unlimited,
        statusPolicy = ResponseBodyLimitStatusPolicy(diagnosticBodyLimitStatusCodes = setOf(401))
    )

    assertEquals(bodyBytes.size, collected.observedByteCount)
}
```

- [ ] **Step 2: Run focused transport test and verify RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest
```

Expected: FAIL because current code reports `Int.MAX_VALUE`.

- [ ] **Step 3: Implement actual-read diagnostic byte count**

In `ResponseBodyCollector.kt`, replace:

```kotlin
val reportedByteCount = if (contentLength >= 0) {
    maxOf(observedByteCount, contentLength.coerceAtMost(Int.MAX_VALUE.toLong()))
} else {
    observedByteCount
}
return CollectedHttpResponse(
    statusCode = statusCode,
    headers = headers,
    bodyBytes = retainedBytes.toByteArray(),
    observedByteCount = reportedByteCount.clampedToInt()
)
```

with:

```kotlin
return CollectedHttpResponse(
    statusCode = statusCode,
    headers = headers,
    bodyBytes = retainedBytes.toByteArray(),
    observedByteCount = observedByteCount.clampedToInt()
)
```

Do not change the terminal-enforced `Content-Length` preflight path; that is a separate policy.

- [ ] **Step 4: Run focused transport tests and verify GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest
```

Expected: PASS.

- [ ] **Step 5: Commit Android diagnostic byte-count change**

Run from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
git status --short
git add src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt \
        src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt
git commit -m "fix: align android diagnostic byte accounting"
```

### Task 4: Android Backend Failure Log Category

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`

- [ ] **Step 1: Write failing log category expectations**

In `NetworkLoggingTest.kt`, replace:

```kotlin
assertEquals("backend:402", event.failure?.category)
assertEquals("backend:499", event.failure?.category)
```

with:

```kotlin
assertEquals("backend_status:402", event.failure?.category)
assertEquals("backend_status:499", event.failure?.category)
```

In `NetworkPipelineTest.kt`, replace:

```kotlin
assertEquals("backend:402", failure.failure?.category)
```

with:

```kotlin
assertEquals("backend_status:402", failure.failure?.category)
```

- [ ] **Step 2: Run focused logging/pipeline tests and verify RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.NetworkLoggingTest --tests com.mavio.network.NetworkPipelineTest
```

Expected: FAIL with category mismatch.

- [ ] **Step 3: Implement category rename**

In `NetworkEventRecorder.kt`, replace:

```kotlin
is NetworkError.Backend -> "backend:${error.statusCode}"
```

with:

```kotlin
is NetworkError.Backend -> "backend_status:${error.statusCode}"
```

- [ ] **Step 4: Run focused tests and verify GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.NetworkLoggingTest --tests com.mavio.network.NetworkPipelineTest
```

Expected: PASS.

- [ ] **Step 5: Commit Android logging category change**

Run from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
git status --short
git add src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt \
        src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt \
        src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git commit -m "fix: align android backend log category"
```

### Task 5: iOS Missing Upload File Progress Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`

- [ ] **Step 1: Write failing iOS upload-progress expectation**

In `NetworkPipelineTests.swift`, rename:

```swift
func testURLSessionUploadFileWithMissingFileReportsProgressThenRequestFailed() async throws
```

to:

```swift
func testURLSessionUploadFileWithMissingFileThrowsFileNotFoundWithoutProgress() async throws
```

Then replace:

```swift
XCTAssertEqual(recorder.values.first, 0)
XCTAssertFalse(recorder.values.contains(1))
XCTAssertFalse(MissingUploadFileURLProtocol.state.wasStarted)
```

with:

```swift
XCTAssertTrue(recorder.values.isEmpty)
XCTAssertFalse(MissingUploadFileURLProtocol.state.wasStarted)
```

- [ ] **Step 2: Run focused Swift test and verify RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`:

```bash
swift test --filter NetworkPipelineTests/testURLSessionUploadFileWithMissingFileThrowsFileNotFoundWithoutProgress
```

Expected: FAIL because current upload code still reports progress `0`.

- [ ] **Step 3: Remove iOS missing-file progress report**

In `NetworkSession.swift`, replace:

```swift
if let reporter,
   case .file(let fileURL) = body,
   !FileManager.default.fileExists(atPath: fileURL.path) {
    reporter.report(
        totalBytesSent: 0,
        totalBytesExpectedToSend: 0
    )
    throw NetworkError.fileNotFound(fileURL.path)
}
```

with:

```swift
if case .file(let fileURL) = body,
   !FileManager.default.fileExists(atPath: fileURL.path) {
    throw NetworkError.fileNotFound(fileURL.path)
}
```

Keep the later `makeUploadTask(for:body:)` file existence guard unchanged.

- [ ] **Step 4: Run focused Swift tests and verify GREEN**

Run:

```bash
swift test --filter NetworkPipelineTests/testURLSessionUploadFileWithMissingFileThrowsFileNotFoundWithoutProgress
swift test --filter NetworkPipelineTests/testPreCancelledURLSessionUploadFileWithMissingFileThrowsCancellationWithoutProgress
```

Expected: PASS.

- [ ] **Step 5: Commit iOS network upload semantics change**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`:

```bash
git status --short
git add Sources/MavioNetwork/Session/NetworkSession.swift \
        Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "fix: skip progress for missing upload files"
```

- [ ] **Step 6: Commit iOS root submodule pointer**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git status --short
git add Packages/MavioNetwork
git commit -m "chore: update ios network submodule for parity followup"
```

### Task 6: Project Governance Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-26-ios-transient-retry-replay-gate.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-26-ios-redirect-replay-gate.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-26-ios-header-policy-centralization.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-26-ios-mavionetwork-submodule-metadata.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-26-android-okhttp-close-determinism.md`
- Add: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` gitlink in Android root after Android network tasks

- [ ] **Step 1: Update completed issue status and acceptance criteria**

For each listed issue, change the first line from:

```markdown
Status: ready-for-agent
```

to:

```markdown
Status: complete
```

For every acceptance criterion in those five issue files, replace `- [ ]` with `- [x]`.

Add this section before `## Blocked by` in each issue:

```markdown
## Completion notes

Implemented in the network runtime hardening work and re-verified during the runtime parity follow-up. The corresponding submodule commits and parent gitlinks are recorded in git history.
```

- [ ] **Step 2: Verify issue tracker cleanup**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
rg -n "Status: ready-for-agent|- \\[ \\]" \
  docs/superpowers/issues/2026-06-26-ios-transient-retry-replay-gate.md \
  docs/superpowers/issues/2026-06-26-ios-redirect-replay-gate.md \
  docs/superpowers/issues/2026-06-26-ios-header-policy-centralization.md \
  docs/superpowers/issues/2026-06-26-ios-mavionetwork-submodule-metadata.md \
  docs/superpowers/issues/2026-06-26-android-okhttp-close-determinism.md
```

Expected: no matches, exit code `1`.

- [ ] **Step 3: Stage the historical plan file**

Run:

```bash
git status --short docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md
git add docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md
```

Expected before `git add`: `?? docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md`.

- [ ] **Step 4: Commit iOS governance cleanup**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git add docs/superpowers/issues/2026-06-26-ios-transient-retry-replay-gate.md \
        docs/superpowers/issues/2026-06-26-ios-redirect-replay-gate.md \
        docs/superpowers/issues/2026-06-26-ios-header-policy-centralization.md \
        docs/superpowers/issues/2026-06-26-ios-mavionetwork-submodule-metadata.md \
        docs/superpowers/issues/2026-06-26-android-okhttp-close-determinism.md \
        docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md
git commit -m "docs: close completed network hardening issues"
```

- [ ] **Step 5: Commit Android root final submodule pointer**

If Tasks 3 or 4 moved `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` after Task 2, run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git status --short
git add mavio-network
git commit -m "chore: update android network submodule for parity followup"
```

Expected: commit only the `mavio-network` gitlink unless app glue changes are still unstaged.

### Task 7: Full Verification and Final Review

**Files:**
- No planned source edits. This task verifies the integrated result.

- [ ] **Step 1: Run full iOS network tests**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`:

```bash
swift test
```

Expected: all tests pass.

- [ ] **Step 2: Run full Android network tests**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 3: Run Android app-networking tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 4: Verify git whitespace and submodule state**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios show --check
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork show --check
git -C /Users/leoqin/Developer/Mavio/mavio_android show --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network show --check
git -C /Users/leoqin/Developer/Mavio/mavio_ios submodule status --recursive
git -C /Users/leoqin/Developer/Mavio/mavio_android submodule status --recursive
```

Expected: no whitespace errors; iOS root points at the new MavioNetwork commit; Android root points at the latest MavioNetworkAndroid commit.

- [ ] **Step 5: Request final code review**

Dispatch a reviewer with this context:

```text
Review the network runtime parity follow-up. Scope: Android removes refresh discard API/behavior, Android diagnostic cap reports actual read bytes, Android backend log category is backend_status:<code>, iOS missing upload file emits no progress before fileNotFound, and local issue/plan governance is cleaned up. Exclude URL/host/path/baseURL/port input-defense findings, timeout parity, and redirect-chain parity. Check for runtime regressions, test coverage gaps, submodule pointer mistakes, and accidental unrelated changes.
```

Expected: reviewer reports no Critical or Important findings. Fix any Critical/Important findings before completion.

---

## Execution Notes

- Do not change timeout defaults or redirect chain limits.
- Do not add URL, host, path, base URL, port, unsafe-host, or literal-host validation.
- Do not collapse unrelated historical issues; only the five listed completed issues are in scope.
- Commit in the repository that owns the changed files. Network submodule commits must happen before parent root gitlink commits.
