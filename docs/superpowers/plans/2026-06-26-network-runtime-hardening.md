# Network Runtime Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Harden network runtime replay, retry, close, header-policy, and submodule behavior while excluding caller-input URL validation changes.

**Architecture:** Keep behavior changes at existing ownership boundaries: iOS redirect policy in the URLSession redirect delegate, iOS retry policy in `TransportRetryPolicy`, Android close determinism in `OkHttpNetworkTransport`, iOS header policy in a shared network-core helper, and submodule metadata in the iOS root repository. Do not change upload URL, path, port, base URL, or literal-host validation in this plan.

**Tech Stack:** Swift Package tests with XCTest for `MavioNetwork`, Kotlin/JVM tests with Gradle and OkHttp MockWebServer for Android, local Markdown issue tracker.

---

## File Structure

- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift`
  - Owns iOS safe redirect decisions.
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Adds redirect replay tests and updates retry contract tests.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
  - Aligns iOS explicit transient retry with endpoint replay rules.
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkHeaderPolicies.swift`
  - Single source of truth for iOS sensitive/protocol header policy.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
  - Uses shared header policy for managed, ambient, and sensitive cache-bypass checks.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkEventRecorder.swift`
  - Uses shared sensitive-header policy for redaction signal.
- Modify: `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
  - Tracks active calls with close completion actions and moves enqueue out of lifecycle lock.
- Modify: `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
  - Adds/updates close determinism tests.
- Create: `.gitmodules`
  - iOS root submodule metadata for `Packages/MavioNetwork`.
- Modify: `Packages/MavioNetwork`
  - iOS root gitlink update after iOS network package commits.
- Modify: `mavio_android/mavio-network`
  - Android root gitlink update after Android network package commits.

## Issues

- `docs/superpowers/issues/2026-06-26-ios-redirect-replay-gate.md`
- `docs/superpowers/issues/2026-06-26-ios-transient-retry-replay-gate.md`
- `docs/superpowers/issues/2026-06-26-android-okhttp-close-determinism.md`
- `docs/superpowers/issues/2026-06-26-ios-header-policy-centralization.md`
- `docs/superpowers/issues/2026-06-26-ios-mavionetwork-submodule-metadata.md`

---

### Task 1: iOS Same-Origin Redirect Replay Gate

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift`

- [ ] **Step 1: Write the failing redirect replay test**

Add this test near `testDefaultManagedSessionAllowsSameOriginRedirect()` in `NetworkPipelineTests.swift`:

```swift
func testDefaultManagedSessionRejectsSameOriginPostRedirect() async throws {
    DefaultManagedSessionRedirectURLProtocol.state.reset(
        routes: [
            "/start": .redirect(to: URL(string: "https://redirect.example.test/final")!),
            "/final": .success(body: "unexpected")
        ]
    )
    let sessionOwner = URLSessionNetworkSession.makeCustomSession { configuration in
        configuration.protocolClasses = [DefaultManagedSessionRedirectURLProtocol.self]
    }
    defer { sessionOwner.invalidateAndCancel() }

    let networkSession = URLSessionNetworkSession(managedSession: sessionOwner)
    var request = URLRequest(url: URL(string: "https://redirect.example.test/start")!)
    request.httpMethod = "POST"
    request.httpBody = Data("payload".utf8)

    let (data, response) = try await networkSession.data(
        for: request,
        responseBodyLimit: .unlimited
    )

    XCTAssertEqual(response.statusCode, HTTPStatusCode.found.rawValue)
    XCTAssertEqual(data, Data())
    XCTAssertEqual(
        DefaultManagedSessionRedirectURLProtocol.state.loadedPaths(forHost: "redirect.example.test"),
        ["/start"]
    )
}
```

- [ ] **Step 2: Run the redirect test to verify it fails**

Run from `Packages/MavioNetwork`:

```bash
swift test --filter MavioNetworkTests.NetworkPipelineTests/testDefaultManagedSessionRejectsSameOriginPostRedirect
```

Expected: FAIL because the current delegate follows same-origin redirects solely by origin.

- [ ] **Step 3: Implement the replay gate**

In `DefaultSafeRedirectDelegate.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)`, add a replay-safe guard after the same-origin check:

```swift
guard let sourceURL = response.url,
      let targetURL = request.url,
      Self.isSameOrigin(sourceURL, targetURL),
      Self.isReplaySafeRedirectSource(task) else {
    completionHandler(nil)
    return
}
```

Add private helpers in `DefaultSafeRedirectDelegate`:

```swift
private static func isReplaySafeRedirectSource(_ task: URLSessionTask) -> Bool {
    guard !(task is URLSessionUploadTask) else {
        return false
    }

    guard let request = task.originalRequest ?? task.currentRequest else {
        return false
    }

    return isReplaySafeRedirectRequest(request)
}

private static func isReplaySafeRedirectRequest(_ request: URLRequest) -> Bool {
    guard request.httpMethod?.uppercased() == "GET" else {
        return false
    }

    return request.httpBody == nil && request.httpBodyStream == nil
}
```

- [ ] **Step 4: Run redirect regression tests**

Run from `Packages/MavioNetwork`:

```bash
swift test --filter MavioNetworkTests.NetworkPipelineTests/testDefaultManagedSessionAllowsSameOriginRedirect
swift test --filter MavioNetworkTests.NetworkPipelineTests/testDefaultManagedSessionRejectsSameOriginPostRedirect
swift test --filter MavioNetworkTests.NetworkPipelineTests/testDefaultManagedSessionRejectsCrossOriginRedirect
```

Expected: all PASS.

- [ ] **Step 5: Commit Task 1**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: gate ios redirects by replay safety"
```

---

### Task 2: iOS Transient Retry Replay Gate

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Change the failing retry contract test**

Replace `testExplicitTransportRetryAllowsNeverReplayPostTransientRetry()` with this test:

```swift
func testExplicitTransportRetryDoesNotReplayNeverPolicyPostTransientRetry() async throws {
    let session = ScriptedNetworkSession(
        outcomes: [
            .failure(URLError(.networkConnectionLost)),
            .success(response(status: .ok, data: Data("must-not-retry".utf8)))
        ]
    )
    let sleeper = RecordingRetrySleeper()
    let client = makeClient(session: session, retrySleeper: { @Sendable duration in
        try await sleeper.sleep(for: duration)
    })
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .post,
        task: .body(.data(Data("payload".utf8))),
        replayPolicy: .never,
        transportRetryPolicy: .retryTransientFailures,
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected request failure")
    } catch NetworkError.requestFailed(let error as URLError) {
        XCTAssertEqual(error.code, .networkConnectionLost)
    } catch {
        XCTFail("Expected networkConnectionLost requestFailed, got \(error)")
    }

    let requestCount = await session.requestCount()
    let sleepCount = await sleeper.sleepCount()
    XCTAssertEqual(requestCount, 1)
    XCTAssertEqual(sleepCount, 0)
}
```

- [ ] **Step 2: Run the retry contract test to verify it fails**

Run from `Packages/MavioNetwork`:

```bash
swift test --filter MavioNetworkTests.NetworkPipelineTests/testExplicitTransportRetryDoesNotReplayNeverPolicyPostTransientRetry
```

Expected: FAIL because current iOS `.retryTransientFailures` retries regardless of replay policy.

- [ ] **Step 3: Implement retry replay gating**

In `TransportRetryPolicy.allowsTransportRetry(_:)`, change `.retryTransientFailures` to use `EndpointReplayRules`:

```swift
private func allowsTransportRetry<Response: Sendable>(_ endpoint: Endpoint<Response>) -> Bool {
    switch endpoint.transportRetryPolicy {
    case .automatic:
        return allowsAutomaticTransportRetry(endpoint)
    case .retryTransientFailures:
        return EndpointReplayRules.allowsReplay(endpoint)
    case .disabled:
        return false
    }
}
```

Do not change `EndpointReplayRules` in this task.

- [ ] **Step 4: Run retry regression tests**

Run from `Packages/MavioNetwork`:

```bash
swift test --filter MavioNetworkTests.NetworkPipelineTests/testTransportRetryPolicyKeepsAutomaticGetPlainTransientRetryBehavior
swift test --filter MavioNetworkTests.NetworkPipelineTests/testExplicitTransportRetryAllowsReplaySafePostTransientRetry
swift test --filter MavioNetworkTests.NetworkPipelineTests/testExplicitTransportRetryDoesNotReplayNeverPolicyPostTransientRetry
```

Expected: all PASS.

- [ ] **Step 5: Commit Task 2**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/TransportRetryPolicy.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: require replay safety for explicit transport retry"
```

---

### Task 3: Android OkHttp Close Determinism

**Files:**
- Modify: `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Update the registered-before-enqueue close test**

In `OkHttpTransportTest.kt`, update `closing after call registration prevents enqueue` so it accepts deterministic cancellation instead of requiring `InvalidRequest` after the call was already registered:

```kotlin
@Test
fun `closing after call registration prevents enqueue`() = runTest {
    val didEnqueue = AtomicBoolean(false)
    val client = OkHttpClient()
    lateinit var transport: OkHttpNetworkTransport
    transport = OkHttpNetworkTransport.testing(
        client = client,
        testingHooks = TestingHooks(
            afterRegisterBeforeEnqueue = {
                transport.close()
            },
            afterEnqueue = {
                didEnqueue.set(true)
            }
        )
    )

    assertFailsWith<CancellationException> {
        withTimeout(1_000) {
            transport.execute(preparedRequest(uri = URI("http://127.0.0.1/register-close-enqueue")))
        }
    }
    assertFalse(didEnqueue.get())
    assertFalse(client.dispatcher.executorService.isShutdown)
}
```

- [ ] **Step 2: Run the updated close test**

Run from `mavio_android`:

```bash
./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.closing after call registration prevents enqueue'
```

Expected: FAIL or hang before implementation; if it already passes, continue because lock/enqueue structure still needs code review cleanup.

- [ ] **Step 3: Track active calls with close actions**

In `OkHttpNetworkTransport.kt`, replace:

```kotlin
private val activeCalls = linkedSetOf<Call>()
```

with:

```kotlin
private val activeCalls = linkedMapOf<Call, () -> Unit>()
```

Update unregister:

```kotlin
private fun unregisterCall(call: Call) {
    synchronized(lifecycleLock) {
        activeCalls.remove(call)
    }
}
```

Update `close()` to invoke captured close actions after leaving the lock:

```kotlin
override fun close() {
    val callsToClose = synchronized(lifecycleLock) {
        if (isClosed) {
            return
        }
        isClosed = true
        activeCalls.values.toList().also { activeCalls.clear() }
    }

    callsToClose.forEach { it() }
    if (!ownsClient) {
        return
    }

    client.dispatcher.cancelAll()
    client.dispatcher.executorService.shutdown()
    client.connectionPool.evictAll()
    client.cache?.close()
}
```

- [ ] **Step 4: Move enqueue outside the lifecycle lock**

Change `enqueueCallIfOpen` to accept a close action and keep `call.enqueue(callback)` outside `synchronized(lifecycleLock)`:

```kotlin
private fun enqueueCallIfOpen(
    call: Call,
    callback: Callback,
    completed: AtomicBoolean,
    closeActiveCall: () -> Unit
) {
    synchronized(lifecycleLock) {
        if (completed.get()) {
            return
        }
        if (isClosed) {
            throw NetworkError.InvalidRequest("Network transport is closed.")
        }
        activeCalls[call] = closeActiveCall
    }

    try {
        testingHooks.afterRegisterBeforeEnqueue()
        if (completed.get()) {
            return
        }
        synchronized(lifecycleLock) {
            if (isClosed) {
                activeCalls.remove(call)
                throw CancellationException("Network transport is closed.")
            }
        }
        call.enqueue(callback)
        testingHooks.afterEnqueue()
    } catch (error: Exception) {
        unregisterCall(call)
        closeActiveCall()
        throw error
    }
}
```

In `executeAttempt`, define the close action before creating the callback:

```kotlin
val closeActiveCall = {
    if (completed.compareAndSet(false, true)) {
        uploadProgressBody.get()?.cancel()
        call.cancel()
        continuation.cancel(CancellationException("Network transport is closed."))
    }
}
```

Then call:

```kotlin
enqueueCallIfOpen(call, callback, completed, closeActiveCall)
```

If imports are needed, add:

```kotlin
import kotlinx.coroutines.cancel
```

If the `cancel` extension is not available for the continuation type in this Kotlin version, use:

```kotlin
continuation.resumeWithException(CancellationException("Network transport is closed."))
```

- [ ] **Step 5: Run Android close regression tests**

Run from `mavio_android`:

```bash
./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.closing after call registration prevents enqueue'
./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.closing transport with injected client cancels active calls without shutting down shared client'
./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.closing transport with injected client rejects new requests'
```

Expected: all PASS without hanging.

- [ ] **Step 6: Commit Task 3**

```bash
git -C mavio_android/mavio-network add src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt
git -C mavio_android/mavio-network commit -m "fix: complete okhttp calls deterministically on close"
```

---

### Task 4: iOS Header Policy Centralization

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkHeaderPolicies.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkEventRecorder.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Run behavior tests before refactor**

Run from `Packages/MavioNetwork`:

```bash
swift test --filter MavioNetworkTests.EndpointPreparationTests/testExternalEndpointStripsAmbientTransportHeadersAndDisablesCookies
swift test --filter MavioNetworkTests.NetworkPipelineTests/testExternalSensitiveHeaderRequestBypassesPreloadedDownloadOptimizedCache
swift test --filter MavioNetworkTests.NetworkPipelineTests/testRequestLoggingRedactsSensitiveHeaders
```

Expected: all PASS before refactor.

- [ ] **Step 2: Create shared header policy**

Create `NetworkHeaderPolicies.swift`:

```swift
//  NetworkHeaderPolicies.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

enum NetworkHeaderPolicies {
    static let mavioManagedHeaderNames: Set<String> = [
        "authorization",
        "proxy-authorization",
        "cookie",
        "set-cookie",
        "host",
        "forwarded",
        "x-forwarded-for",
        "x-forwarded-host",
        "x-forwarded-proto",
        "cache-control",
        "pragma",
        "x-app-code",
        "x-app-version",
        "x-app-platform",
        "x-app-platform-version",
        "x-app-time"
    ]

    static let retiredMavioClientHeaderNames: Set<String> = [
        "x-client-time",
        "x-app-id",
        "x-os-name",
        "x-os-version",
        "x-device-model"
    ]

    static let externalAmbientHeaderNames: Set<String> = [
        "authorization",
        "proxy-authorization",
        "cookie",
        "set-cookie",
        "host",
        "forwarded",
        "x-forwarded-for",
        "x-forwarded-host",
        "x-forwarded-proto",
        "cache-control",
        "pragma"
    ]

    static let ambientHeaderPrefixes = ["x-forwarded-"]

    private static let sensitiveHeaderNames: Set<String> = [
        "authorization",
        "proxy-authorization",
        "cookie",
        "set-cookie",
        "x-api-key",
        "api-key",
        "x-goog-api-key"
    ]

    static func isSensitive(_ name: String) -> Bool {
        sensitiveHeaderNames.contains(name.lowercased())
    }
}
```

- [ ] **Step 3: Replace duplicated policy in request preparation**

In `EndpointRequestPreparer.swift`, replace:

```swift
excludingCaseInsensitive: mavioManagedHeaderNames.union(retiredMavioClientHeaderNames),
excludingCaseInsensitivePrefixes: ambientHeaderPrefixes
```

with:

```swift
excludingCaseInsensitive: NetworkHeaderPolicies.mavioManagedHeaderNames
    .union(NetworkHeaderPolicies.retiredMavioClientHeaderNames),
excludingCaseInsensitivePrefixes: NetworkHeaderPolicies.ambientHeaderPrefixes
```

Replace:

```swift
excludingCaseInsensitive: externalAmbientHeaderNames,
excludingCaseInsensitivePrefixes: ambientHeaderPrefixes
```

with:

```swift
excludingCaseInsensitive: NetworkHeaderPolicies.externalAmbientHeaderNames,
excludingCaseInsensitivePrefixes: NetworkHeaderPolicies.ambientHeaderPrefixes
```

Replace `containsSensitiveCacheBypassHeader` body with:

```swift
return headers.keys.contains(NetworkHeaderPolicies.isSensitive)
```

Delete the now-unused computed policy properties from `EndpointRequestPreparer`.

- [ ] **Step 4: Replace duplicated policy in event logging**

In `NetworkEventRecorder.logRequest`, replace:

```swift
let hasSensitiveHeaders = headers.keys.contains { sensitiveHeaderNames.contains($0.lowercased()) }
```

with:

```swift
let hasSensitiveHeaders = headers.keys.contains(NetworkHeaderPolicies.isSensitive)
```

Delete the now-unused `sensitiveHeaderNames` computed property from `NetworkEventRecorder`.

- [ ] **Step 5: Run header policy regression tests**

Run from `Packages/MavioNetwork`:

```bash
swift test --filter MavioNetworkTests.EndpointPreparationTests/testExternalEndpointStripsAmbientTransportHeadersAndDisablesCookies
swift test --filter MavioNetworkTests.NetworkPipelineTests/testExternalSensitiveHeaderRequestBypassesPreloadedDownloadOptimizedCache
swift test --filter MavioNetworkTests.NetworkPipelineTests/testRequestLoggingRedactsSensitiveHeaders
```

Expected: all PASS.

- [ ] **Step 6: Commit Task 4**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkHeaderPolicies.swift Sources/MavioNetwork/Core/EndpointRequestPreparer.swift Sources/MavioNetwork/Core/NetworkEventRecorder.swift
git -C Packages/MavioNetwork commit -m "refactor: centralize ios network header policy"
```

---

### Task 5: iOS Submodule Metadata

**Files:**
- Create: `.gitmodules`

- [ ] **Step 1: Verify current failure**

Run from `mavio_ios`:

```bash
git submodule status --recursive
```

Expected: FAIL with `fatal: no submodule mapping found in .gitmodules for path 'Packages/MavioNetwork'`.

- [ ] **Step 2: Add `.gitmodules` mapping**

Create `.gitmodules` at the iOS root:

```ini
[submodule "Packages/MavioNetwork"]
	path = Packages/MavioNetwork
	url = https://github.com/LeoQingit/MavioNetwork.git
```

- [ ] **Step 3: Verify submodule status**

Run from `mavio_ios`:

```bash
git submodule status --recursive
git ls-tree HEAD Packages/MavioNetwork
```

Expected:

- `git submodule status --recursive` succeeds.
- `git ls-tree` reports `Packages/MavioNetwork` as a gitlink. The target commit may be newer than `9cece3fffc0c43f58e4560df3d0043383d2d412e` if Tasks 1, 2, or 4 advanced the iOS network package.

- [ ] **Step 4: Commit Task 5**

```bash
git add .gitmodules Packages/MavioNetwork
git commit -m "chore: update ios network submodule metadata"
```

---

### Task 6: Android Parent Gitlink Update

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- [ ] **Step 1: Verify Android parent sees the submodule update**

Run from `mavio_android`:

```bash
git status --short
git diff --submodule
```

Expected: `mavio-network` is modified because Task 3 committed inside the Android network submodule.

- [ ] **Step 2: Commit Android parent gitlink**

Run from `mavio_android`:

```bash
git add mavio-network
git commit -m "chore: update android network submodule"
```

Expected: Android parent repository records the new `mavio-network` commit.

---

### Task 7: Final Verification

**Files:**
- Verify all changed files across iOS root, iOS network package, Android root, and Android network package.

- [ ] **Step 1: Run iOS network package tests**

Run from `Packages/MavioNetwork`:

```bash
swift test
```

Expected: PASS.

- [ ] **Step 2: Run Android network tests**

Run from `mavio_android`:

```bash
./gradlew :mavio-network:test
```

Expected: PASS.

- [ ] **Step 3: Verify submodule metadata**

Run from `mavio_ios`:

```bash
git submodule status --recursive
```

Expected: PASS, no missing `.gitmodules` mapping error.

- [ ] **Step 4: Inspect dirty state**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
```

Expected: only intentional commits/working-tree changes remain. Preserve the pre-existing untracked file `docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md`.

- [ ] **Step 5: Final review**

Dispatch a final read-only code-review subagent over the complete diff. The reviewer must verify:

- No caller-input URL validation changes were included.
- iOS redirect and retry semantics match the approved spec.
- Android close path cannot hang registered/queued/active callers.
- Header policy behavior is preserved while duplicated lists are removed.
- `.gitmodules` maps the existing iOS gitlink.
