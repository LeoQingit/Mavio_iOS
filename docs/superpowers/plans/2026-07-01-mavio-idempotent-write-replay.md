# Mavio Idempotent Write Replay Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mark every currently exposed Mavio non-GET endpoint as explicitly replay-safe and eligible for transient/status retry on iOS and Android.

**Architecture:** Keep global replay defaults conservative and opt in at endpoint factory boundaries only. Tests enumerate the scoped factories and verify `replaySafe` plus `retryTransientFailures` so future endpoints do not accidentally inherit unsafe defaults.

**Tech Stack:** Swift Package tests for `MavioNetwork`; Kotlin/JVM Gradle tests for `mavio-network`; existing `EndpointReplayPolicy` and `EndpointTransportRetryPolicy` APIs.

## Execution Status

Complete as of 2026-07-01. Both platforms now opt the scoped Mavio non-GET endpoint factories into explicit replay-safe auth replay and transient/status retry. The change uses only the existing endpoint replay and retry policy APIs; no global defaults, counters, idempotency headers, URL/path validation, or protocol-header policy behavior changed.

Verification completed:

- `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests --quiet`
- `swift test --package-path Packages/MavioNetwork --quiet`
- `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.MavioBackendApiTest' --rerun-tasks`
- `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --rerun-tasks`
- Scoped diff checks for the modified iOS and Android network files.

---

### Task 1: iOS Endpoint Replay Policy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift`

- [ ] **Step 1: Write the failing policy test**

Add a test in `MavioBackendAPITests` that builds the twelve scoped non-GET endpoints and asserts:

```swift
XCTAssertEqual(endpoint.replayPolicy, .replaySafe)
XCTAssertEqual(endpoint.transportRetryPolicy, .retryTransientFailures)
```

- [ ] **Step 2: Run RED**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter MavioBackendAPITests/testMavioWriteEndpointsOptIntoReplaySafeTransientRetry
```

Expected: FAIL because current factories still use `.automatic`.

- [ ] **Step 3: Add minimal iOS endpoint opt-ins**

In `MavioAuthAPI`, `MavioUserAPI`, and `MavioVerificationAPI`, add `replayPolicy: .replaySafe` and `transportRetryPolicy: .retryTransientFailures` to each scoped non-GET endpoint factory. Do not modify GET factories.

- [ ] **Step 4: Run GREEN**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter MavioBackendAPITests/testMavioWriteEndpointsOptIntoReplaySafeTransientRetry
```

Expected: PASS.

### Task 2: Android Endpoint Replay Policy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/MavioBackendApiTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioAuthApi.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioVerificationApi.kt`

- [ ] **Step 1: Write the failing policy test**

Add imports for `EndpointReplayPolicy` and `EndpointTransportRetryPolicy`, then add a test in `MavioBackendApiTest` that builds the twelve scoped non-GET endpoints and asserts:

```kotlin
assertEquals(EndpointReplayPolicy.ReplaySafe, endpoint.replayPolicy)
assertEquals(EndpointTransportRetryPolicy.RetryTransientFailures, endpoint.transportRetryPolicy)
```

- [ ] **Step 2: Run RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew test --tests com.mavio.network.MavioBackendApiTest --rerun-tasks
```

Expected: FAIL because current factories still use `Automatic`.

- [ ] **Step 3: Add minimal Android endpoint opt-ins**

In `MavioAuthApi`, `MavioUserApi`, and `MavioVerificationApi`, add `replayPolicy = EndpointReplayPolicy.ReplaySafe` and `transportRetryPolicy = EndpointTransportRetryPolicy.RetryTransientFailures` to each scoped non-GET endpoint factory. Do not modify GET factories.

- [ ] **Step 4: Run GREEN**

Run:

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew test --tests com.mavio.network.MavioBackendApiTest --rerun-tasks
```

Expected: PASS.

### Task 3: Final Verification

**Files:**
- No additional source files.

- [ ] **Step 1: Run iOS full package tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
```

Expected: PASS.

- [ ] **Step 2: Run Android full network tests**

Run from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew test
```

Expected: PASS.

- [ ] **Step 3: Check formatting whitespace**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
```

Expected: no output.
