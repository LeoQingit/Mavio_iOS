# Android Network Strict Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restore the Android network test gate and fix the approved strict-review runtime, lifecycle, parity, and module-boundary issues.

**Architecture:** Keep policy and OkHttp behavior inside `mavio-network`; keep app glue JVM-first and free of production OkHttp dependencies. Use small vertical fixes with behavior tests first, preserve accepted non-goals, and update governance docs where current contracts change.

**Tech Stack:** Kotlin/JVM 17, kotlinx.coroutines, kotlinx.serialization, OkHttp 4.12 in `mavio-network`, MockWebServer in tests, Gradle Kotlin DSL, local markdown issue tracker.

---

## File Structure

- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`: assert real shared fixture counts instead of empty fixtures.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RedirectPolicyContractFixtureTest.kt`: keep fixture-driven redirect assertions and verify non-followed redirect bodies are empty.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`: return empty bodies for non-followed redirect responses and classify timeout failures as request failures.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`: add focused redirect body and timeout classification transport tests where useful.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`: add internal wrapped-cancellation helper without changing public error cases.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`: use wrapped-cancellation helper for cancellation classification.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`: stop refresh retries on wrapped cancellation.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`: add timeout retry behavior coverage.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`: add wrapped-cancellation refresh behavior coverage.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`: close owned transport and auth session best-effort with suppressed exceptions.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt` or `EndpointContractTest.kt`: add client close suppression tests using public/internal test seams already used in the module.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`: reject direct refresh load/commit after close.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`: clear refresh client box after close and use generated app network profile.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkEnvironmentProvider.kt`: use generated profile default and keep explicit production/debug factories.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`: remove production OkHttp dependency and generate `GeneratedAppNetworkProfile.kt`.
- Create generated source at build time under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build/generated/source/mavioAppNetworkProfile/...`: no checked-in generated file.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`: update environment tests, remove reflection-based fake client, and test through public `NetworkClient` plus MockWebServer.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`: add close-after-direct-call guards.
- Create `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingSourceAuditTest.kt`: assert app main sources do not import `okhttp3`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`: update the app environment contract from production-only to generated profile selected debug/release semantics.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/*.md`: update local issues created before implementation with completion notes.

---

### Task 1: Restore Shared Contract Fixture And Redirect Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RedirectPolicyContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`

- [ ] **Step 1: Update the loader smoke test to expect real fixture cases**

Replace the body of `reads shared contract fixture documents` with:

```kotlin
@Test
fun `reads shared contract fixture documents`() {
    val expectedMinimumCaseCounts = mapOf(
        "ssrf-hosts.json" to 11,
        "header-policy.json" to 4,
        "redirect-policy.json" to 5
    )

    expectedMinimumCaseCounts.forEach { (name, minimumCaseCount) ->
        val document = ContractFixtureLoader.loadDocument(name)

        assertEquals(1, document.version, name)
        assertTrue(
            document.cases.size >= minimumCaseCount,
            "$name should keep shared contract coverage"
        )
    }
}
```

Add the import if missing:

```kotlin
import kotlin.test.assertTrue
```

- [ ] **Step 2: Run the focused loader test and verify RED is gone**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.ContractFixtureLoaderTest --rerun-tasks
```

Expected: the loader test passes against real sibling iOS fixtures.

- [ ] **Step 3: Add explicit non-followed redirect empty-body assertion**

In `RedirectPolicyContractFixtureTest`, keep the existing fixture loop. Add an assertion before `assertContentEquals(...)` to make failures clearer:

```kotlin
if (testCase.arrayStrings("expectedLoadedPaths").size == 1) {
    assertEquals(302, response.statusCode, name)
    assertEquals(0, response.bodyBytes.size, "$name should not retain non-followed redirect body")
}
```

- [ ] **Step 4: Run redirect fixture test and verify RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.RedirectPolicyContractFixtureTest --rerun-tasks
```

Expected: fails on same-origin POST/body/uploadData/cross-origin GET cases because Android currently returns the mock redirect response body.

- [ ] **Step 5: Empty non-followed redirect bodies in transport**

In `OkHttpNetworkTransport.onResponse`, after the redirect-following decision block and before `ResponseBodyCollector.collect(...)`, add:

```kotlin
if (redirectCount == null && response.code.isRedirectStatus()) {
    val headers = response.headers.names().associateWith { name ->
        response.headers.values(name)
    }
    response.close()
    if (completed.compareAndSet(false, true)) {
        unregisterCall(call)
        continuation.resume(
            HttpAttemptResult.Collected(
                CollectedHttpResponse(
                    statusCode = response.code,
                    headers = headers,
                    bodyBytes = ByteArray(0),
                    observedByteCount = 0
                )
            )
        )
    }
    return
}
```

If the compiler rejects reading `response.code` after `response.close()`, store `val statusCode = response.code` before closing and use that variable.

- [ ] **Step 6: Verify GREEN for contract fixture and redirect tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.ContractFixtureLoaderTest --tests com.mavio.network.RedirectPolicyContractFixtureTest --rerun-tasks
```

Expected: both test classes pass.

- [ ] **Step 7: Commit Task 1**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt src/test/kotlin/com/mavio/network/RedirectPolicyContractFixtureTest.kt src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: align android redirect contract fixtures"
```

---

### Task 2: Fix Timeout And Wrapped Cancellation Classification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] **Step 1: Write a timeout retry regression test**

In `NetworkPipelineTest`, add a test near the transport retry tests:

```kotlin
@Test
fun `plain get retries call timeout as transient request failure`() = runTest {
    val server = MockWebServer()
    server.enqueue(
        MockResponse()
            .setHeadersDelay(300, TimeUnit.MILLISECONDS)
            .setBody("late")
    )
    server.enqueue(MockResponse().setResponseCode(200).setBody("""{"value":"ok"}"""))
    server.start()

    try {
        val client = NetworkClient(
            environment = NetworkEnvironment(URI(server.url("/").toString())),
            deviceInfo = TestDeviceInfoProvider(),
            sessionConfiguration = NetworkSessionConfiguration(
                callTimeout = 100.toDuration(DurationUnit.MILLISECONDS)
            )
        )

        val response = client.send(sampleEndpoint())

        assertEquals(SampleResponse("ok"), response)
        assertEquals(2, server.requestCount)
    } finally {
        server.shutdown()
    }
}
```

Use existing sample endpoint/test device helpers in the file if names differ. Add imports for `MockResponse`, `MockWebServer`, `TimeUnit`, `DurationUnit`, `toDuration`, and `URI` only if missing.

- [ ] **Step 2: Verify timeout test RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.plain get retries call timeout as transient request failure' --rerun-tasks
```

Expected: fails because call timeout is surfaced as cancellation or no retry occurs.

- [ ] **Step 3: Write wrapped cancellation refresh test**

In `TokenRefreshCoordinatorTest`, add a test:

```kotlin
@Test
fun `wrapped cancellation stops refresh retry`() = runTest {
    val coordinator = TokenRefreshCoordinator()
    val loader = RecordingRefreshLoader(
        loadError = NetworkError.RequestFailed(CancellationException("cancelled refresh"))
    )

    assertFailsWith<CancellationException> {
        coordinator.refresh(loader)
    }

    assertEquals(1, loader.loadCount)
}
```

If `RecordingRefreshLoader` uses a different constructor shape, add a minimal local loader in the test class:

```kotlin
private class WrappedCancellationLoader : AuthSessionRefreshLoading {
    var loadCount = 0

    override suspend fun loadRefreshedSession(): AuthSessionRefreshResult {
        loadCount += 1
        throw NetworkError.RequestFailed(CancellationException("cancelled refresh"))
    }

    override suspend fun commitRefreshedSession(result: AuthSessionRefreshResult) = Unit
}
```

- [ ] **Step 4: Verify wrapped cancellation test RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.wrapped cancellation stops refresh retry' --rerun-tasks
```

Expected: fails because the wrapped cancellation is retried as a normal refresh failure.

- [ ] **Step 5: Add internal cancellation classifier**

In `NetworkError.kt`, add after the sealed class:

```kotlin
internal fun Throwable.isNetworkCancellation(): Boolean {
    return when (this) {
        is CancellationException -> true
        is NetworkError.RequestFailed -> cause.isNetworkCancellation()
        is NetworkError.DecodingFailed -> cause.isNetworkCancellation()
        else -> false
    }
}
```

Add import:

```kotlin
import kotlin.coroutines.cancellation.CancellationException
```

- [ ] **Step 6: Use classifier in `EndpointPipeline`**

Replace:

```kotlin
if ((error as? NetworkError.RequestFailed)?.cause is CancellationException) {
    val cancellation = error.cause as CancellationException
    eventRecorder.logCancellation(cancellation, prepared, context, attempt, startNanos)
    throw cancellation
}
```

with:

```kotlin
if (error.isNetworkCancellation()) {
    val cancellation = CancellationException("Network request was cancelled.").apply {
        initCause(error)
    }
    eventRecorder.logCancellation(cancellation, prepared, context, attempt, startNanos)
    throw cancellation
}
```

Import `isNetworkCancellation` if needed.

- [ ] **Step 7: Use classifier in refresh loading**

In `TokenRefreshCoordinator.loadRefreshedSession`, update the generic catch:

```kotlin
} catch (error: Throwable) {
    currentCoroutineContext().ensureActive()
    if (error.isNetworkCancellation()) {
        throw CancellationException("Token refresh was cancelled.").apply {
            initCause(error)
        }
    }
    lastError = error
}
```

Import `com.mavio.network.core.isNetworkCancellation`.

- [ ] **Step 8: Stop treating OkHttp timeout as caller cancellation**

In `OkHttpNetworkTransport.mapTransportFailure`, replace the `call.isCanceled()` branch with a branch that only maps explicit cancellation markers to cancellation. Add a private marker:

```kotlin
private class ExplicitCallCancellation(message: String) : CancellationException(message)
```

Change coroutine cancellation and transport close paths to pass explicit cancellation exceptions through existing completion instead of relying on `call.isCanceled()`. Keep `InterruptedIOException`, `SocketTimeoutException`, and OkHttp timeout exceptions wrapped as `NetworkError.RequestFailed`.

The resulting `mapTransportFailure` should be:

```kotlin
private fun mapTransportFailure(call: Call, error: Exception): Exception {
    if (error is CancellationException) {
        return error
    }
    if (error is NetworkError) {
        return error
    }
    return NetworkError.RequestFailed(error)
}
```

Do not reintroduce `call.isCanceled()` for timeout classification.

- [ ] **Step 9: Verify focused GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.plain get retries call timeout as transient request failure' --tests 'com.mavio.network.TokenRefreshCoordinatorTest.wrapped cancellation stops refresh retry' --rerun-tasks
```

Expected: both focused tests pass.

- [ ] **Step 10: Run broader network retry/auth tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest --tests com.mavio.network.TokenRefreshCoordinatorTest --rerun-tasks
```

Expected: both test classes pass.

- [ ] **Step 11: Commit Task 2**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/main/kotlin/com/mavio/network/core/NetworkError.kt src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: classify android network cancellation precisely"
```

---

### Task 3: Close And Lifecycle Resource Hygiene

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] **Step 1: Write failing `NetworkClient.close()` suppression test**

In `NetworkPipelineTest` or an existing client lifecycle test file, add:

```kotlin
@Test
fun `network client close attempts auth session when owned transport close fails`() {
    val transport = ThrowingCloseTransport()
    val authSession = CloseRecordingAuthSession(throwOnClose = true)
    val client = NetworkClient(
        environment = NetworkEnvironment(URI("https://api.mavio.test")),
        authSession = authSession,
        deviceInfo = TestDeviceInfoProvider(),
        transport = transport,
        ownsTransport = true
    )

    val failure = assertFailsWith<IllegalStateException> {
        client.close()
    }

    assertEquals("transport close failed", failure.message)
    assertEquals(1, authSession.closeCount)
    assertEquals(1, failure.suppressed.size)
    assertEquals("auth close failed", failure.suppressed.single().message)
}
```

Add local helpers:

```kotlin
private class ThrowingCloseTransport : NetworkTransport {
    override suspend fun execute(request: PreparedRequest, progress: ((Double) -> Unit)?): CollectedHttpResponse {
        error("not used")
    }

    override fun close() {
        throw IllegalStateException("transport close failed")
    }
}

private class CloseRecordingAuthSession(
    private val throwOnClose: Boolean
) : AuthSessionRefreshing, AutoCloseable {
    var closeCount = 0

    override suspend fun accessToken(policy: AuthTokenRefreshPolicy): AuthSessionAccessToken {
        return AuthSessionAccessToken.Current("token")
    }

    override suspend fun handleRefreshFailure() = Unit

    override fun close() {
        closeCount += 1
        if (throwOnClose) {
            throw IllegalStateException("auth close failed")
        }
    }
}
```

Use existing imports/types from the test file.

- [ ] **Step 2: Verify client close test RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.network client close attempts auth session when owned transport close fails' --rerun-tasks
```

Expected: fails because auth session is not closed after transport close throws.

- [ ] **Step 3: Implement best-effort close**

Replace `NetworkClient.close()` body after the CAS with:

```kotlin
var closeFailure: Throwable? = null

if (ownsTransport) {
    try {
        transport.close()
    } catch (error: Throwable) {
        closeFailure = error
    }
}

try {
    (authSession as? AutoCloseable)?.close()
} catch (error: Throwable) {
    val primary = closeFailure
    if (primary != null) {
        primary.addSuppressed(error)
    } else {
        closeFailure = error
    }
}

closeFailure?.let { throw it }
```

- [ ] **Step 4: Write failing app auth close guard tests**

In `AppAuthSessionCoordinatorTest`, add:

```kotlin
@Test
fun `load refreshed session after close throws cancellation`() = runTest {
    val coordinator = AppAuthSessionCoordinator(
        userCore = UserCore(),
        refreshTokenLoader = { JwtDetail(token = "new-token", expiresAt = null) }
    )

    coordinator.close()

    assertFailsWith<CancellationException> {
        coordinator.loadRefreshedSession()
    }
}

@Test
fun `commit refreshed session after close throws stale commit`() = runTest {
    val coordinator = AppAuthSessionCoordinator(
        userCore = UserCore(),
        refreshTokenLoader = { JwtDetail(token = "new-token", expiresAt = null) }
    )
    val loaded = coordinator.loadRefreshedSession()

    coordinator.close()

    assertFailsWith<AppAuthSessionCoordinatorError.StaleRefreshCommit> {
        coordinator.commitRefreshedSession(loaded)
    }
}
```

- [ ] **Step 5: Verify app auth guard tests RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.load refreshed session after close throws cancellation' --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.commit refreshed session after close throws stale commit' --rerun-tasks
```

Expected: at least one test fails because direct calls after close are not guarded.

- [ ] **Step 6: Guard direct app auth calls**

In `AppAuthSessionCoordinator.loadRefreshedSession()`, add at the top:

```kotlin
if (closed.get()) {
    throw CancellationException("App auth session coordinator is closed.")
}
```

In `commitRefreshedSession(...)`, add inside the mutex before reading `refreshID`:

```kotlin
if (closed.get()) {
    throw AppAuthSessionCoordinatorError.StaleRefreshCommit()
}
```

- [ ] **Step 7: Write refresh client box cleanup test**

In `MavioAPIClientTest`, add a test using an injected close counter:

```kotlin
@Test
fun `production auth coordinator clears refresh client box during close`() {
    val closeCount = AtomicInteger(0)
    val dependencies = MavioAPIClient.Dependencies.production(
        environmentProvider = AppNetworkEnvironmentProvider.production(),
        deviceInfoProvider = AppDeviceInfoProvider.placeholderForTesting(),
        logger = NoopNetworkLogger(),
        sessionOwner = NetworkSessionOwner(),
        closeSessionOwner = { closeCount.incrementAndGet() }
    )
    val client = MavioAPIClient.makeClient(dependencies)

    client.close()
    client.close()

    assertEquals(1, closeCount.get())
}
```

This test should pass after implementation and protect against double-close retention behavior. If it already passes before implementation, add a source audit assertion that `refreshClientBox.client = null` appears in the close-owned-resources block.

- [ ] **Step 8: Clear refresh client box in finally**

In `MavioAPIClient.makeAppAuthSessionCoordinator`, change:

```kotlin
closeOwnedResources = {
    refreshClientBox.client?.close()
    closeSessionOwner()
}
```

to:

```kotlin
closeOwnedResources = {
    try {
        refreshClientBox.client?.close()
    } finally {
        refreshClientBox.client = null
        closeSessionOwner()
    }
}
```

- [ ] **Step 9: Verify focused GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.network client close attempts auth session when owned transport close fails' --rerun-tasks
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest --tests com.mavio.app.networking.MavioAPIClientTest --rerun-tasks
```

Expected: focused lifecycle tests pass.

- [ ] **Step 10: Commit network submodule and Android root changes**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add src/main/kotlin/com/mavio/network/core/NetworkClient.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: close android network resources best effort"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-network mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "fix: harden android app auth lifecycle close"
```

---

### Task 4: Debug Environment Profile Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkEnvironmentProvider.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [ ] **Step 1: Replace production-only environment source tests**

In `MavioAPIClientTest`, replace `environment provider defaults to production and can build explicit debug testing environment` with:

```kotlin
@Test
fun `environment provider shared follows generated profile and explicit factories remain available`() {
    val shared = AppNetworkEnvironmentProvider.shared.environment
    val production = AppNetworkEnvironmentProvider.production().environment
    val debug = AppNetworkEnvironmentProvider.debugTesting().environment

    assertEquals(URI("https://api.mavio.ai"), production.baseUrl)
    assertFalse(production.isDebug)
    assertEquals(URI("http://testing.api.mavio.ai:9000"), debug.baseUrl)
    assertTrue(debug.isDebug)

    when (GeneratedAppNetworkProfile.value) {
        "debug" -> {
            assertEquals(URI("http://testing.api.mavio.ai:9000"), shared.baseUrl)
            assertTrue(shared.isDebug)
        }
        "release" -> {
            assertEquals(URI("https://api.mavio.ai"), shared.baseUrl)
            assertFalse(shared.isDebug)
        }
        else -> error("Unexpected generated profile: ${GeneratedAppNetworkProfile.value}")
    }
}
```

Remove tests that require `val shared = production()` or ban generated/profile selection. Keep tests that ban runtime system properties/environment variables.

- [ ] **Step 2: Verify environment test RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' --rerun-tasks
```

Expected: fails because `GeneratedAppNetworkProfile` does not exist.

- [ ] **Step 3: Generate profile source in Gradle**

In `mavio-app-networking/build.gradle.kts`, add before `dependencies`:

```kotlin
val generatedProfileDir = layout.buildDirectory.dir("generated/source/mavioAppNetworkProfile/main")

val generateAppNetworkProfile by tasks.registering {
    val profile = providers.gradleProperty("mavio.appNetworkProfile")
        .orElse("release")
    inputs.property("mavio.appNetworkProfile", profile)
    outputs.dir(generatedProfileDir)

    doLast {
        val value = profile.get().lowercase()
        require(value == "debug" || value == "release") {
            "mavio.appNetworkProfile must be 'debug' or 'release'"
        }
        val output = generatedProfileDir.get().file("com/mavio/app/networking/GeneratedAppNetworkProfile.kt").asFile
        output.parentFile.mkdirs()
        output.writeText(
            """
            package com.mavio.app.networking

            internal object GeneratedAppNetworkProfile {
                const val value: String = "$value"
            }
            """.trimIndent() + "\n"
        )
    }
}

kotlin {
    sourceSets.named("main") {
        kotlin.srcDir(generatedProfileDir)
    }
}

tasks.named("compileKotlin") {
    dependsOn(generateAppNetworkProfile)
}
```

Merge this with the existing `kotlin { jvmToolchain(17) }` block instead of creating duplicate conflicting blocks.

- [ ] **Step 4: Use generated profile in provider**

In `AppNetworkEnvironmentProvider`, change `shared`:

```kotlin
val shared = when (GeneratedAppNetworkProfile.value) {
    "debug" -> debugTesting()
    else -> production()
}
```

Keep explicit `production()` and `debugTesting()` factories unchanged.

- [ ] **Step 5: Update contract docs**

In `docs/android-network-contract.md`, replace the production-only shared environment paragraph with:

```markdown
- The current app glue is JVM-first. `MavioAPIClient.shared` still requires one-shot explicit configuration through `MavioAPIClient.configureShared(deviceInfoProvider)` before use. The configured shared environment is selected by the generated `mavio.appNetworkProfile`: `debug` maps to `http://testing.api.mavio.ai:9000` with `isDebug=true`, and `release` maps to `https://api.mavio.ai` with `isDebug=false`. Production shutdown is intentionally not exposed through the shared accessor.
```

- [ ] **Step 6: Verify release/default and debug profile behavior**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' --rerun-tasks
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' -Pmavio.appNetworkProfile=debug --rerun-tasks
```

Expected: first run uses release/production, second run uses debug/testing.

- [ ] **Step 7: Commit Task 4**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking/build.gradle.kts mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkEnvironmentProvider.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt docs/android-network-contract.md
git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "feat: generate android app network profile"
```

---

### Task 5: App Glue Dependency Boundary And Public API Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingSourceAuditTest.kt`

- [ ] **Step 1: Add source audit test**

Create `AppNetworkingSourceAuditTest.kt`:

```kotlin
package com.mavio.app.networking

import java.nio.file.Files
import java.nio.file.Path
import kotlin.io.path.extension
import kotlin.io.path.isRegularFile
import kotlin.test.Test
import kotlin.test.assertFalse

class AppNetworkingSourceAuditTest {
    @Test
    fun `app networking main sources do not import okhttp`() {
        val sourceRoot = Path.of("mavio-app-networking/src/main/kotlin")
        val offenders = Files.walk(sourceRoot).use { paths ->
            paths
                .filter { it.isRegularFile() && it.extension == "kt" }
                .filter { Files.readString(it).contains("import okhttp3") }
                .map { sourceRoot.relativize(it).toString() }
                .toList()
        }

        assertFalse(
            offenders.isNotEmpty(),
            "OkHttp must stay behind mavio-network transport boundary: $offenders"
        )
    }
}
```

- [ ] **Step 2: Verify audit test GREEN before dependency removal**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppNetworkingSourceAuditTest --rerun-tasks
```

Expected: passes because app main sources currently do not import OkHttp.

- [ ] **Step 3: Remove production OkHttp dependency**

In `mavio-app-networking/build.gradle.kts`, delete:

```kotlin
implementation("com.squareup.okhttp3:okhttp:4.12.0")
```

Keep:

```kotlin
testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
```

- [ ] **Step 4: Rewrite reflection-based app client test helper**

In `MavioAPIClientTest`, delete `scriptedNetworkClient(...)` and `ScriptedNetworkClient`. Replace tests that use them with MockWebServer-backed public clients.

Use this helper:

```kotlin
private fun mockServerClient(server: MockWebServer): NetworkClient {
    return MavioAPIClient.makeClient(
        MavioAPIClient.Dependencies.production(
            environmentProvider = AppNetworkEnvironmentProvider(
                NetworkEnvironment(URI(server.url("/").toString()))
            ),
            deviceInfoProvider = AppDeviceInfoProvider.placeholderForTesting(),
            logger = NoopNetworkLogger(),
            authSession = NoopAuthSession
        )
    )
}
```

For shared override tests, enqueue server responses and assert request count:

```kotlin
MockWebServer().use { server ->
    server.enqueue(MockResponse().setResponseCode(200).setBody("shared-response"))
    server.start()
    val client = mockServerClient(server)

    val response = MavioAPIClient.withSharedClientForTesting(client) {
        MavioAPIClient.shared.send(rawDataEndpoint())
    }

    assertContentEquals("shared-response".encodeToByteArray(), response)
    assertEquals(1, server.requestCount)
}
```

Use existing endpoint helpers if present; otherwise add:

```kotlin
private fun rawDataEndpoint(): Endpoint<ByteArray> {
    return Endpoint(
        destination = NetworkDestination.Mavio(MavioPath.static("/test"), MavioAuthPolicy.None),
        method = HttpMethod.Get,
        responseDecoder = ResponseDecoder.rawData()
    )
}
```

- [ ] **Step 5: Verify no reflection remains**

Run:

```bash
rg -n "Class\\.forName|Proxy\\.newProxyInstance|getConstructor\\(|isAccessible|NetworkTransport|CollectedHttpResponse" /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt
```

Expected: no matches for reflection/internal transport construction.

- [ ] **Step 6: Run app networking tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --rerun-tasks
```

Expected: app networking tests pass without a production OkHttp dependency.

- [ ] **Step 7: Commit Task 5**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking/build.gradle.kts mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingSourceAuditTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "refactor: keep app networking off okhttp internals"
```

---

### Task 6: Final Integration Verification And Governance

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-android-network-contract-redirect-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-android-network-timeout-cancellation-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-android-network-close-lifecycle-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-android-network-debug-profile-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-android-network-app-boundary-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-android-network-strict-review-final-verification.md`

- [ ] **Step 1: Run full Android network test gate**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 2: Run debug profile focused verification**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' -Pmavio.appNetworkProfile=debug --rerun-tasks
```

Expected: debug profile test passes and verifies testing endpoint.

- [ ] **Step 3: Run source and stale-symbol audits**

Run:

```bash
rg -n "Class\\.forName|Proxy\\.newProxyInstance|getConstructor\\(|isAccessible|CollectedHttpResponse|NetworkTransport" /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt
rg -n "implementation\\(\"com\\.squareup\\.okhttp3:okhttp" /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts
rg -n "production-only shared environment|runtime debug default gate|shared environment must be declared directly as production" /Users/leoqin/Developer/Mavio/mavio_android/docs /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test
```

Expected: all commands return no matches.

- [ ] **Step 4: Run git whitespace checks**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
```

Expected: no output.

- [ ] **Step 5: Update local issues**

Update the issue files created before implementation to `Status: complete`, check their acceptance criteria, and add completion notes pointing to the relevant commits and test commands. Keep issue bodies concise and aligned with the local issue template.

- [ ] **Step 6: Commit governance issue updates**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios add docs/superpowers/issues/2026-06-27-android-network-contract-redirect-remediation.md docs/superpowers/issues/2026-06-27-android-network-timeout-cancellation-remediation.md docs/superpowers/issues/2026-06-27-android-network-close-lifecycle-remediation.md docs/superpowers/issues/2026-06-27-android-network-debug-profile-remediation.md docs/superpowers/issues/2026-06-27-android-network-app-boundary-remediation.md docs/superpowers/issues/2026-06-27-android-network-strict-review-final-verification.md
git -C /Users/leoqin/Developer/Mavio/mavio_ios commit -m "docs: close android network strict review issues"
```

- [ ] **Step 7: Final code review**

Dispatch a final reviewer over:

- Android root commits from this plan.
- Android `mavio-network` commits from this plan.
- iOS issue/spec/plan docs from this plan.

The reviewer must check runtime regressions, iOS parity, test gaps, module-boundary leakage, and accidental changes to non-goals.

Expected: no unresolved Critical or Important findings.
