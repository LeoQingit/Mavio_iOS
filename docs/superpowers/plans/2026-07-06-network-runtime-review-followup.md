# Network Runtime Review Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest network runtime review findings with TDD, parity-preserving runtime fixes, and accurate HITL/governance tracking.

**Architecture:** Keep fixes inside existing platform ownership boundaries. Android transport response ownership is fixed in `OkHttpNetworkTransport`; iOS auth cleanup is fixed through `UserCore` generation-conditional session clearing; Android retained-body equality is aligned to iOS metadata-only value semantics.

**Tech Stack:** Swift/XCTest/Swift Testing package tests, Kotlin/JUnit/Gradle, OkHttp, local markdown issue tracker.

---

### Task 1: Android Response Collection Pre-start Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [x] **Step 1: Write the failing regression test**

Add a test named `canceling before response body collection starts closes response`. It should use a dispatcher or executor that prevents the body-collection coroutine from running immediately, start a request that receives a response, cancel the caller before the queued collection runs, then assert the response body or server connection is closed.

- [x] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.canceling before response body collection starts closes response' --rerun-tasks
```

Expected: test fails because the handed-off `Response` is not closed when cancellation wins before collection starts.

- [x] **Step 3: Implement ownership handoff guard**

In `OkHttpNetworkTransport.onResponse`, track whether the collection coroutine has entered response ownership before it calls `ResponseBodyCollector.collect(...)`. If cancellation/completion wins before that point, close the response directly. Once ownership starts, rely on `ResponseBodyCollector.collect(response.use { ... })`.

- [x] **Step 4: Verify GREEN**

Run the focused test above and then:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest' --rerun-tasks
```

Expected: focused test and transport suite pass.

### Task 2: iOS Refresh-failure Generation Cleanup

**Files:**
- Modify: `Mavio/Domain/UserCore.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Read-only parity check: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`

- [x] **Step 1: Write the failing iOS regression test**

Add a test named `testAppAuthSessionCoordinatorRefreshFailureDoesNotClearNewLoginSession`. The test should seed an old token, start `handleRefreshFailure()` with `beforeSetLoginVCForTesting` blocked, update `UserCore` with a new token while cleanup is pending, release the cleanup, and assert the new token remains and login navigation was not called for the stale cleanup.

- [x] **Step 2: Verify RED**

Run:

```bash
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshFailureDoesNotClearNewLoginSession CODE_SIGNING_ALLOWED=NO
```

Expected: test fails because current iOS cleanup calls `userCore.clearSession()` unconditionally.

- [x] **Step 3: Add conditional clear to UserCore**

Add:

```swift
func clearSessionIfSessionGeneration(_ expectedGeneration: UInt64) -> Bool {
    guard sessionGenerationValue == expectedGeneration else {
        return false
    }
    sessionGenerationValue &+= 1
    token = nil
    user = nil
    return true
}
```

- [x] **Step 4: Bind cleanup to captured generation**

Capture `userCore.sessionGeneration()` at the start of `handleRefreshFailure()` and store it on `PendingRefreshFailureClear`. Replace unconditional `clearSession()` and login navigation with conditional clear; call `setLoginVC()` only when the clear succeeds.

- [x] **Step 5: Verify GREEN and parity**

Run the focused iOS test and existing app-auth tests. Confirm Android already uses `clearSessionIfSessionGeneration` and run its focused coordinator tests.

### Task 3: Android RetainedResponseBody Metadata Equality

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ByteArraySemanticsTest.kt`

- [x] **Step 1: Write failing metadata equality/hash tests**

Add tests named:

- `retained response body equality uses safe metadata not raw bytes`
- `retained response body hash code uses safe metadata not raw bytes`
- `network errors use retained body metadata equality`

- [x] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.ByteArraySemanticsTest' --rerun-tasks
```

Expected: new tests fail because Android compares `storedData.contentEquals`.

- [x] **Step 3: Implement metadata-only equality/hash**

Update `RetainedResponseBody.equals` and `hashCode` to use `originalByteCount`, `retainedByteCount`, `isTruncated`, and empty/non-empty state, matching iOS.

- [x] **Step 4: Verify GREEN**

Run the focused ByteArraySemantics test and Android network tests.

### Task 4: Android Raw Transport ABI Guard

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`
- Possibly modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Possibly modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/NetworkTransport.kt`

- [x] **Step 1: Write/strengthen source audit**

Add assertions that public app consumers cannot instantiate raw transport or pass raw `NetworkTransport` through a public constructor. Package-private Java access from `NetworkSessionOwner` may remain if it is not public API.

- [x] **Step 2: Verify audit catches current exposure**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.SourceContractAuditTest' --rerun-tasks
```

- [x] **Step 3: Apply minimal ABI guard**

If the audit shows an actual public JVM constructor or public raw transport surface, narrow it with Kotlin `internal`, Java package-private access, or `@JvmSynthetic` without breaking existing supported constructors.

- [x] **Step 4: Verify GREEN**

Run `SourceContractAuditTest` and Android network tests.

### Task 5: HITL and Governance Documentation

**Files:**
- Modify: `docs/network-review/README.md`
- Modify or create local issues under `docs/superpowers/issues/`

- [x] **Step 1: Update HITL index**

Ensure required GitHub checks and production certificate/SPKI pinning are explicitly listed as open HITL items and not claimed as source-level fixes.

- [x] **Step 2: Track real-backend logging metadata risk**

Add or update an issue for production real-backend logs exposing secret file paths/device IDs. Keep it scoped to logging metadata, not URL/baseURL validation.

- [x] **Step 3: Clarify upload memory docs**

Document that memory-backed Gemini data overloads are intended for small payloads, while file-backed replay-safe uploads may create a disk snapshot and are constrained by platform file-size behavior.

- [x] **Step 4: Verify docs**

Run targeted `rg` checks for stale claims such as active production pinning or required checks being enforced.

### Task 6: Final Verification and Multi-agent Review

**Files:**
- Modify: final verification issue under `docs/superpowers/issues/`
- Read-only review across iOS and Android repos

- [x] **Step 1: Run focused tests from Tasks 1-4**

Run all focused commands recorded above.

- [x] **Step 2: Run broader gates where feasible**

Run iOS package tests, iOS NetworkWiring focused suite, Android `:mavio-network:test`, Android `:mavio-app-networking:test`, and CI validators if environment allows.

- [x] **Step 3: Dispatch final read-only agents**

Use multiple agents to review runtime behavior, parity, security/governance docs, API surface, and test coverage.

- [x] **Step 4: Record final evidence**

Create or update the final verification issue with exact commands, pass/fail status, and any HITL blockers that remain outside code.

### Task 7: iOS Proactive Refresh Failure + Fallback 401 Parity

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] **Step 1: Write the failing regression test**

Add a test proving that when proactive refresh fails with a non-cancellation network error, the request uses the fallback token, receives 401, reports refresh failure cleanup once, and returns terminal unauthorized instead of surfacing the proactive refresh error.

- [x] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/<new-test-name>
```

Expected: the test fails because `handleRefreshFailure(_:)` throws the proactive refresh underlying error before returning terminal unauthorized.

- [x] **Step 3: Implement minimal parity fix**

Make the unauthorized path treat `proactiveRefreshFailure` as terminal unauthorized after invoking the refresh-failure handler. Preserve cancellation behavior: cancellation still throws `CancellationError`.

- [x] **Step 4: Verify GREEN**

Run the focused test and the package network tests that cover auth retry behavior.

### Task 8: Android Refresh Gate API Surface Guard

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`

- [x] **Step 1: Write the failing source/API audit**

Add assertions that `TokenRefreshFailureReportGate` does not expose public generation mutation or destructive-read methods, and that refresh-failure context handling does not expose internal coordination state as broad app API.

- [x] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.SourceContractAuditTest' --rerun-tasks
```

Expected: audit fails on current public `bindSessionGenerationIfUnset`, `updateSessionGeneration`, `takeSessionGeneration`, and `current` surface.

- [x] **Step 3: Narrow the surface**

Mark generation APIs as Kotlin `internal` and avoid public Java ABI where possible. Keep `markReportedIfNeeded()` available if it is part of the supported failure-report contract. If `AuthSessionRefreshFailureContextHandler` must remain public for app integration, document it as advanced integration while keeping gate state mutation hidden.

- [x] **Step 4: Verify GREEN**

Run the focused audit and Android network tests touching auth refresh.

### Task 9: Android Plain Close Commit-begun Safety

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [x] **Step 1: Write the failing race regression test**

Add a test that blocks `commitRefreshedSession` after `TokenRefreshCoordinator` has begun commit but before the app coordinator lock is acquired, calls plain `close()`, releases the commit, and asserts the token commit is not converted into `StaleRefreshCommit`.

- [x] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.<new-test-name>' --rerun-tasks
```

Expected: current plain `close()` makes commit fail stale after commit has begun.

- [x] **Step 3: Implement close semantics**

Make plain `close()` avoid invalidating commit-begun work. Prefer reusing the same drain-aware close path as `closeAndDrain()` if it can remain synchronous enough for `AutoCloseable`; otherwise track commit-in-progress and defer staged-session clearing until the commit path exits.

- [x] **Step 4: Verify GREEN**

Run the focused app coordinator test and the app networking test suite.

### Task 10: P2 Runtime Hardening Batch

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/NetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/Endpoint.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkTask.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/RequestBody.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/Http.kt`
- Test: matching iOS app tests and Android unit tests

- [x] **Step 1: Add focused failing tests**

Cover iOS cancellation while waiting for pending refresh-failure cleanup, iOS owned auth close semantics, Android lease registry retention behavior, Android retained response body internal-copy count or owned-bytes path, and Android safe `toString()`.

- [x] **Step 2: Verify RED**

Run each focused test before implementation.

- [x] **Step 3: Implement minimal fixes**

Use cancellable waits on iOS, close owned app auth state on iOS client close, remove weak-map self-retention or make ownership explicit on Android, add internal owned-byte access where needed, and redact/summarize public `toString()` output.

- [x] **Step 4: Verify GREEN**

Run focused suites and broader network tests.

### Task 11: Contract Fixture and Governance Cleanup

**Files:**
- Modify: `NetworkContractFixtures/`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `docs/superpowers/issues/*.md`
- Modify: `docs/network-review/README.md`

- [x] **Step 1: Add auth/401 replay shared fixture**

Encode the policy matrix for method, replay rule, proactive refresh failure, fallback 401, and expected terminal behavior.

- [x] **Step 2: Wire both platforms to the fixture**

Add loader smoke assertions and platform-specific fixture tests.

- [x] **Step 3: Clean governance drift**

Update CI/HITL issue statuses, Android response body issue scope, Gradle verification backlog, and review README historical/current wording.

- [x] **Step 4: Verify**

Run fixture loader tests, focused auth replay tests, and `rg` checks for stale wording.
