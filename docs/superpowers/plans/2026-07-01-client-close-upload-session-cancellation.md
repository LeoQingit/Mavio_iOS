# Client Close Upload Session Cancellation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `NetworkClient.close()` cancel all in-flight work started by that client, including iOS dedicated upload timeout sessions, and verify Android already has the same semantics for upload timeout calls.

**Architecture:** iOS will register per-upload `ManagedURLSession` instances with the client lifecycle while they are active. `close()` will invalidate the primary owned session and every registered dedicated upload session; normal upload completion will unregister and keep the existing `finishTasksAndInvalidate()` cleanup. Android uses one `OkHttpNetworkTransport` with active-call cancellation even for upload timeout profiles, so this slice adds a regression test without production changes unless the test proves otherwise.

**Tech Stack:** Swift Package Manager/XCTest, Kotlin/JUnit/Gradle, URLProtocol, MockWebServer/OkHttp.

---

### Task 1: iOS close cancels dedicated upload timeout sessions

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] **Step 1: Add the failing iOS regression test**

Add `testNetworkClientCloseCancelsDedicatedUploadTimeoutSession` next to the existing dedicated upload cancellation test. Use `BlockingUploadURLProtocol`, an `.uploadData` endpoint with `.largeFileUploadOptimized`, wait until the upload starts, call `client.close()`, and assert the task throws cancellation and `BlockingUploadURLProtocol.state.waitUntilStopped(timeout:)` succeeds.

- [x] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsDedicatedUploadTimeoutSession
```

Expected before implementation: failure or timeout because `client.close()` does not cancel the dedicated upload session.

- [x] **Step 3: Implement active upload session registration**

Add lifecycle methods that register/unregister active `ManagedURLSession` instances and make `close()` invalidate all registered upload sessions. Pass lightweight register/unregister closures into `EndpointPipeline`. In `performUpload`, register the dedicated upload session immediately after creation, then unregister in `defer` before `finishTasksAndInvalidate()`.

- [x] **Step 4: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsDedicatedUploadTimeoutSession
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadTimeoutProfileDedicatedSessionCompletesCancellationPath
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsInFlightOwnedURLSessionRequest
```

Expected: all pass.

### Task 2: Android close semantics regression for upload timeout calls

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] **Step 1: Add Android regression test**

Add a test that sends an upload endpoint using `UploadTimeoutProfile.LargeFileUploadOptimized` against a `MockWebServer` dispatcher that never responds. Wait until the request arrives, call `client.close()`, and assert the send coroutine fails with `CancellationException`.

- [x] **Step 2: Verify Android test**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.closing real client cancels active upload timeout profile calls'
```

Expected: pass with no Android production changes.

### Task 3: Final verification and commits

- [x] **Step 1: Run focused iOS and Android suites**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*close*' --tests 'com.mavio.network.OkHttpTransportTest.*upload timeout*'
```

- [x] **Step 2: Run diff checks**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_ios diff --check -- docs/superpowers/plans/2026-07-01-client-close-upload-session-cancellation.md
```

- [x] **Step 3: Commit only scoped files**

Commit nested iOS package changes, nested Android package test changes, then iOS root plan/submodule pointer and Android root submodule pointer if changed. Do not stage unrelated backend contract sync or workspace configuration changes.

## Verification Notes

- RED confirmed: the new iOS close/dedicated-upload regression test hung before the lifecycle registry implementation because `NetworkClient.close()` could not reach the dedicated upload `URLSession`.
- GREEN focused iOS: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsDedicatedUploadTimeoutSession`
- GREEN focused Android: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.closing real client cancels active upload timeout profile calls'`
- GREEN iOS regression suite: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests`
- GREEN iOS package suite: `swift test --package-path Packages/MavioNetwork --quiet` executed 410 tests.
- GREEN Android package suite: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --rerun-tasks`
- Diff checks passed for the scoped iOS and Android network files.
