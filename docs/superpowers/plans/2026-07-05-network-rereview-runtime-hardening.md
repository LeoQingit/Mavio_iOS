# Network Rereview Runtime Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the July 5 rereview runtime, parity, CI, and tracker findings without expanding URL/host/path/baseURL input-defense scope.

**Architecture:** Use narrow, platform-local TDD fixes for runtime behavior, shared fixtures for parity, and metadata-only changes for CI pins and issues. Android active call cleanup stays inside `OkHttpNetworkTransport`; iOS auth generation parity is implemented at `UserCore` so the actual token write is conditional.

**Tech Stack:** Swift actors/XCTest/SwiftPM; Kotlin coroutines/OkHttp/JUnit/Gradle; local markdown issue tracker.

---

### Task 1: Android Pre-Enqueue Cancellation Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Write the failing test**

Add a test that completes after `afterRegisterBeforeEnqueue` and asserts `close()` does not invoke the registered close callback for a stale active call.

- [ ] **Step 2: Run red**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest'
```

Expected: the new test fails because the registered call remains in `activeCalls`.

- [ ] **Step 3: Implement green**

In `enqueueCallIfOpen`, when `completed.get()` becomes true after `afterRegisterBeforeEnqueue()`, call `unregisterCall(call)` before returning. Do not raw-cancel in that private branch; cancellation remains owned by the caller's cancellation path.

- [ ] **Step 4: Verify green**

Re-run the focused test command above. Expected: PASS.

### Task 2: iOS App Auth Generation-Aware Commit

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Domain/UserCore.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write the failing test**

Add a test that stages a refreshed token, clears/replaces the `UserCore` session before commit, then verifies commit throws stale refresh and the old refreshed token is not written.

- [ ] **Step 2: Run red**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests
```

Expected: the new test fails because `UserCore.update(token:)` is unconditional.

- [ ] **Step 3: Implement green**

Add `sessionGeneration()` and `updateTokenIfSessionGeneration(token:expectedGeneration:)` to `UserCore`, increment generation in `clearSession()`, capture the store generation when staging, and call the conditional update during commit.

- [ ] **Step 4: Verify green**

Re-run the focused `NetworkWiringTests`. Expected: PASS.

### Task 3: Retry-After Overflow Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/retry-http-status.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RetryHTTPStatusContractFixtureTests.swift` if needed
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures/retry-http-status.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`

- [ ] **Step 1: Write the failing fixture case**

Add a shared `retry-after-overflow-delta-clamps` case with `Retry-After` set to a very large non-negative decimal string and expected retry delay of 5000 ms.

- [ ] **Step 2: Run red**

Run both fixture tests:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter RetryHTTPStatusContractFixtureTests
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home /Users/leoqin/Developer/Mavio/mavio_android/gradlew -p /Users/leoqin/Developer/Mavio/mavio_android :mavio-network:test --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest'
```

Expected: Android fails because overflow numeric values fall back to jitter instead of clamp.

- [ ] **Step 3: Implement green**

Detect non-negative decimal strings after `toLongOrNull()` fails and return `MaxServerRetryDelay`.

- [ ] **Step 4: Verify green and mirror**

Run both fixture tests and `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh`.

### Task 4: CI Pin And Issue Tracker Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt`
- Modify: stale issue files under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [ ] **Step 1: Update pin**

Set iOS `android-ref.txt` to current Android root `a0648c038c22d3b270d3973eb4f4680e78e0aac5`.

- [ ] **Step 2: Clean tracker metadata**

Mark obsolete open issues complete or superseded, and update stale pin references in final verification issue notes.

- [ ] **Step 3: Verify metadata**

Run CI validators:

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: PASS.

### Task 5: Android Redirect Timeout Test Flake

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Write or adjust the test first**

Change the redirect timeout test so its assertion still proves the redirected attempt receives a smaller timeout than the original attempt without depending on a narrow `Thread.sleep(80)` scheduling window.

- [ ] **Step 2: Run red if introducing a stricter source-audit test**

If adding a source audit for timing primitives, run it before production/test changes and verify it fails on the existing `Thread.sleep(80)`.

- [ ] **Step 3: Implement green**

Use existing hooks or a widened monotonic assertion to remove scheduler-sensitive behavior.

- [ ] **Step 4: Verify green**

Run focused `OkHttpTransportTest`.

### Final Verification

- [ ] Run `git diff --check`.
- [ ] Run focused iOS and Android tests from Tasks 1-5.
- [ ] Run fixture mirror and CI validators.
- [ ] Dispatch multi-agent read-only review over changed areas.
