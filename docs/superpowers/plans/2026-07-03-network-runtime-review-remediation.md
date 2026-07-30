# Network Runtime Review Remediation Implementation Plan

Status: historical-complete. This plan records the executed July 3 runtime review remediation; current truth is tracked by the completed `2026-07-03-network-runtime-*` issues and follow-up verification notes.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the July 3 dual-platform network runtime review findings without expanding public API or touching deferred URL input-defense work.

**Architecture:** Keep runtime behavior inside existing platform seams. Use shared fixtures for cross-platform contracts, behavior tests for lifecycle/cancellation, and CI scripts for reproducibility gates.

**Tech Stack:** Swift, XCTest, SwiftPM, Kotlin, kotlinx.coroutines test, OkHttp, Gradle, Bash, local markdown issues.

---

### Task 1: iOS Queued Upload Final Progress

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write the failing iOS behavior test**

Replace the current `testQueuedUploadProgressDoesNotRunAfterSuccess` expectation with a strong terminal delivery test:

```swift
func testQueuedUploadProgressEmitsFinalOneAfterSuccess() async throws {
    let progressQueue = DispatchQueue(label: "com.mavio.tests.success-progress")
    progressQueue.suspend()
    var shouldResumeQueue = true
    defer {
        if shouldResumeQueue {
            progressQueue.resume()
        }
    }

    let recorder = ProgressRecorder()
    let session = CompletingProgressNetworkSession(
        progressValue: 0.5,
        uploadResponse: response(status: .ok, data: Data("ok".utf8))
    )
    let client = makeClient(session: session)
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/object")!),
        method: .put,
        task: .uploadData(
            Data("chunk".utf8),
            options: UploadOptions(progressCallbackQueue: progressQueue)
        ),
        responseDecoder: .rawData
    )

    let data = try await client.send(endpoint, progress: { recorder.append($0) })

    XCTAssertEqual(data, Data("ok".utf8))
    resumeAndDrain(progressQueue, shouldResumeQueue: &shouldResumeQueue)
    XCTAssertEqual(recorder.values.last, 1.0)
}
```

- [ ] **Step 2: Run the focused iOS test and confirm RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testQueuedUploadProgressEmitsFinalOneAfterSuccess
```

Expected: fails because queued final `1.0` is dropped after `send` returns.

- [ ] **Step 3: Implement terminal delivery**

Add a terminal emit path in `NetworkProgressRelay` that captures the handler before queue dispatch and ignores later cancellation for the already-approved terminal success event:

```swift
func emitTerminal(_ value: Double, queue: DispatchQueue?) {
    let progress = lock.withLock {
        guard !isCancelled else {
            return nil as (@Sendable (Double) -> Void)?
        }
        return self.progress
    }
    guard let progress else { return }
    if let queue {
        queue.async {
            progress(value)
        }
    } else {
        progress(value)
    }
}
```

Change endpoint upload completion to call `emitTerminal(1.0, queue: options.progressCallbackQueue)`. Keep intermediate progress on `emit` so cancellation still suppresses in-flight best-effort callbacks.

- [ ] **Step 4: Run focused and upload progress tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testQueuedUploadProgressEmitsFinalOneAfterSuccess
swift test --package-path Packages/MavioNetwork --filter UploadProgress
```

Expected: all pass.

- [ ] **Step 5: Verify Android already satisfies the strong terminal contract**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*upload*progress*'
```

Expected: Android upload terminal progress tests pass or reveal a parity gap to fix before continuing.

### Task 2: Client Close And Borrowed Owner Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkClientLifecycleTests.swift` or closest existing lifecycle test file
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`

- [ ] **Step 1: Add borrowed-owner behavior tests**

Add tests that prove closing a borrowed client prevents new sends but does not close the shared owner/transport. The observable behavior is:

```swift
let client = NetworkClient(..., managedSession: sharedOwner)
client.close()
XCTAssertThrowsError(try client.ensureOpenForTestingOrSendProbe())
XCTAssertFalse(sharedOwner.invalidatedByBorrowedClient)
```

```kotlin
val client = NetworkClient(..., sessionOwner = sharedOwner)
client.close()
assertFailsWith<NetworkError.InvalidRequest> { client.send(endpoint()) }
assertFalse(sharedOwner.transportClosed)
```

Use existing test doubles rather than adding public APIs.

- [ ] **Step 2: Run focused tests and confirm current behavior**

Run focused Swift/Kotlin tests. If current behavior already matches, keep the tests as regression coverage.

- [ ] **Step 3: Clarify docs/comments**

Update constructor comments so both platforms explicitly say borrowed/shared owners remain caller-owned and in-flight work must be cancelled by task/coroutine cancellation or owner close.

- [ ] **Step 4: Run focused lifecycle tests**

Run the focused lifecycle suites on both platforms.

### Task 3: Android Response Body Collector Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Write a cancellation test**

Add an OkHttp transport test with a synthetic `ResponseBody` whose source emits chunks without blocking. Cancel the coroutine after `onResponse` begins. Assert:

```kotlin
assertTrue(body.closed)
assertTrue(body.readCount < body.totalChunks)
assertFalse(progress.contains(1.0))
```

- [ ] **Step 2: Run the focused test and confirm RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection'
```

- [ ] **Step 3: Add cancellation signal**

Thread a lightweight cancellation predicate into collection:

```kotlin
fun collect(..., isCanceled: () -> Boolean = { false }): CollectedHttpResponse
```

Check it before each `source.read` and after each chunk. If canceled, throw `CancellationException("Network response collection was cancelled.")`.

- [ ] **Step 4: Pass the call state**

Call collector as:

```kotlin
ResponseBodyCollector.collect(
    response = response,
    responseBodyLimit = request.responseBodyLimit,
    statusPolicy = request.responseBodyLimitStatusPolicy,
    isCanceled = { call.isCanceled() || completed.get() }
)
```

- [ ] **Step 5: Run focused transport tests**

Run the focused cancellation test plus existing response body limit tests.

### Task 4: CI And Real-Backend Reproducibility

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/gradle/wrapper/gradle-wrapper.properties`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`

- [ ] **Step 1: Formalize Gradle wrapper checksum**

Fetch the official checksum for Gradle 9.4.1 bin distribution from Gradle services and add:

```properties
distributionSha256Sum=<official sha256>
```

- [ ] **Step 2: Add real-backend fail-closed tests**

Add tests proving CI/real-backend mode fails when verification code is missing, and local fallback only works with an explicit opt-in env such as:

```text
MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1
```

- [ ] **Step 3: Implement env loading**

Both platforms should read `MAVIO_TEST_VERIFICATION_CODE` or `MAVIO_REAL_BACKEND_VERIFICATION_CODE`. If neither exists and opt-in is absent, throw/fail before making network calls.

- [ ] **Step 4: Keep local opt-in convenience**

If `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1`, use `037941` for local manual testing only.

- [ ] **Step 5: Run config tests**

Run Swift real-backend configuration tests, Android real-backend support tests, and `ruby Scripts/validate-network-ci-config.rb`.

### Task 5: Shared Runtime Contract Fixtures And Docs

**Files:**
- Create/Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/upload-progress.json`
- Create/Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/upload-timeout-profile.json`
- Create/Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/http-status-error-body.json`
- Modify iOS fixture tests under `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/`
- Modify Android fixture tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [ ] **Step 1: Add upload-progress fixture**

Fixture cases:

```json
[
  {"name":"success-emits-terminal-one","task":"uploadData","outcome":"decodeSuccess","expectsFinalOne":true},
  {"name":"http-failure-no-terminal-one","task":"uploadData","outcome":"httpFailure","expectsFinalOne":false},
  {"name":"decode-failure-no-terminal-one","task":"uploadData","outcome":"decodeFailure","expectsFinalOne":false},
  {"name":"cancel-no-terminal-one","task":"uploadData","outcome":"cancelled","expectsFinalOne":false}
]
```

- [ ] **Step 2: Add timeout profile fixture**

Lock standard/uploadOptimized/largeFile budgets and document platform connectivity semantics.

- [ ] **Step 3: Add HTTP status error body fixture**

Lock retained bytes, original byte count, truncation, and backend-shaped external body classification.

- [ ] **Step 4: Implement both platform fixture tests**

Tests should consume the same JSON files and assert platform outputs match fixture expectations.

- [ ] **Step 5: Run shared fixture suites**

Run focused fixture tests on both platforms.

### Task 6: Multi-Agent Review And Final Gates

**Files:**
- Modify issue completion notes under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [ ] **Step 1: Run focused gates from each task**
- [ ] **Step 2: Run iOS package tests if toolchain allows**
- [ ] **Step 3: Run Android `:mavio-network:test` and affected app-networking/test-support tests**
- [ ] **Step 4: Dispatch at least three review agents: iOS runtime, Android runtime, CI/contract parity**
- [ ] **Step 5: Fix reviewer findings or record non-blocking residual risk**
