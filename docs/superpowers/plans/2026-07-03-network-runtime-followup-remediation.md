# Network Runtime Follow-Up Remediation Implementation Plan

Status: historical-complete. This plan records the executed July 3 runtime follow-up remediation; current truth is tracked by the completed `2026-07-03-network-runtime-*`, real-backend, fixture, and sensitive-write issues.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest dual-platform runtime review findings while preserving the existing public API and deferred URL input-defense boundary.

**Architecture:** Apply narrow internal fixes in the network runtime, real-backend test support, app instrumentation host, shared fixtures, and Gradle lock state. Use focused TDD regressions first, then run package and script gates.

**Tech Stack:** Swift, XCTest, SwiftPM, Kotlin, kotlinx.coroutines, OkHttp, Gradle dependency locking, Bash, local markdown issues.

---

### Task 1: Queued Upload Progress Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing iOS test**

Add `testQueuedTerminalUploadProgressDoesNotRunAfterCancellationBeforeQueueExecutes`, using a suspended queue, `NetworkProgressRelay.emitTerminal(1.0, queue:)`, `cancel()`, queue resume, and an assertion that no terminal value was delivered.

- [ ] **Step 2: Confirm RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testQueuedTerminalUploadProgressDoesNotRunAfterCancellationBeforeQueueExecutes
```

Expected before implementation: failure with queued `[1.0]`.

- [ ] **Step 3: Implement guarded queued terminal delivery**

Keep terminal delivery alive across successful send completion, but route queued terminal callbacks through the relay so cancellation before queue execution suppresses the terminal event. Release the progress closure after pending terminal callbacks drain.

- [ ] **Step 4: Confirm GREEN**

Run the new test plus existing queued success/release tests.

### Task 2: Android Terminal Progress And OkHttp Resume Funnel

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write the failing Android cancellation test**

Add `upload terminal progress cancellation remains cancellation`, where the terminal progress callback throws `CancellationException` and `send` must complete with `CancellationException`.

- [ ] **Step 2: Confirm RED**

Run the focused Gradle test and verify the old behavior swallows observer cancellation.

- [ ] **Step 3: Preserve cancellation**

Add an explicit `catch (CancellationException)` before best-effort progress observer error swallowing.

- [ ] **Step 4: Guard exceptional continuation resumes**

Replace direct `resumeWithException` calls in OkHttp exceptional callback paths with `tryResumeWithException` plus `completeResume`, sharing the same one-shot behavior as success.

- [ ] **Step 5: Confirm GREEN**

Run the new progress test plus existing OkHttp close race tests.

### Task 3: Android App-Facing Real-Backend Instrumentation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`

- [ ] **Step 1: Add app facade injection**

Allow `RealBackendLifecycleRunner` to accept a token-scoped `NetworkClient` factory so Android instrumentation can use `MavioAPIClient.makeTestingClient(...)`.

- [ ] **Step 2: Move instrumentation secret to app-private storage**

Write the verification code through `run-as com.mavio.androidtest` into the test app files directory and clean it up with `run-as`.

- [ ] **Step 3: Add fallback cleanup after password mutation**

If cleanup by token fails, sign in with the updated password first, then the original password, and delete the account with the fresh token.

- [ ] **Step 4: Confirm compile**

Run `:mavio-android-test-host:compileDebugAndroidTestKotlin`.

### Task 4: Structured Timeout Fixture And Lockfile Consistency

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/upload-timeout-profile.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures/upload-timeout-profile.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/gradle.lockfile`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-real-backend-testing.md`

- [ ] **Step 1: Structure connectivity semantics**

Replace free-text upload timeout connectivity notes with JSON objects that assert iOS `URLSession` connectivity wait semantics and Android OkHttp fail-fast call-timeout semantics.

- [ ] **Step 2: Assert exact fixture fields**

Update both platform fixture tests to decode and assert the structured fields rather than only checking prose exists.

- [ ] **Step 3: Refresh test-host locks through Gradle**

Use `./gradlew :mavio-android-test-host:dependencies --configuration debugAndroidTestRuntimeClasspath --write-locks` and the compile classpath equivalent after adding the app facade dependency.

- [ ] **Step 4: Confirm fixtures and config**

Run Swift fixture test, Android fixture test, fixture mirror diff, Bash syntax checks, and CI config validation.

### Task 5: Multi-Agent Review And Final Gates

**Files:**
- Review-only across iOS and Android worktrees.

- [ ] **Step 1: Dispatch parallel review agents**

Ask independent agents to review runtime cancellation/progress, Android instrumentation/secret handling, shared fixtures/docs parity, and CI/supply-chain lock consistency.

- [ ] **Step 2: Fix confirmed findings**

Apply only findings that are in scope and backed by code evidence.

- [ ] **Step 3: Run final gates**

Run focused iOS tests, Android network tests, Android app instrumentation compile, script validation, fixture diff, and config validation.
