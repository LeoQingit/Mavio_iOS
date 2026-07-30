# Network Review Remediation Batch 17 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the accepted non-GitHub findings from the latest multi-agent network review while explicitly skipping the `http-status-error-body.originalByteCount` fixture item.

**Architecture:** Keep fixes narrow: strengthen Android local gates, add missing Android/iOS behavioral tests and shared fixtures, and make iOS retry/upload replay behavior match the existing runtime contract. Do not introduce public APIs.

**Tech Stack:** Swift/XCTest/SwiftPM for `Packages/MavioNetwork`, Kotlin/JUnit/Gradle for Android app-networking and mavio-network, shared JSON fixtures under `NetworkContractFixtures`.

---

### Task 1: Android Fixture Mirror Strict Mode

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror-tests.sh` if present

- [ ] Add a strict-mode branch that fails when canonical fixtures are missing under CI/release validation.
- [ ] Preserve local default warning behavior when no strict env is set.
- [ ] Add or update shell tests to assert missing canonical path fails under strict mode.
- [ ] Run the shell test and the mirror validator.

### Task 2: Android App Auth Test Trust

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] Add request-count/no-refresh assertions to the signOut 401 test.
- [ ] Add a refreshable protected endpoint with no local token end-to-end test.
- [ ] Include the new behavior tests in `requiredAppNetworkingTests`.
- [ ] Remove or reduce brittle source-body checks that duplicate the behavior tests.
- [ ] Run focused app-networking tests and `requiredAppNetworkingTests`.

### Task 3: Shared App Auth Session Fixture

**Files:**
- Create or modify shared fixture files under `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures`
- Mirror fixture and manifest into `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures`
- Add fixture tests in iOS app tests and Android app-networking tests if the fixture is app-level

- [ ] Add a small shared fixture for signOut/login-required generation behavior.
- [ ] Consume it from both platform-local app tests.
- [ ] Update fixture manifests on both sides.
- [ ] Run the focused app auth tests.

### Task 4: Auth 401 Replay Upload Fixtures

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/auth-401-replay.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures/auth-401-replay.json`
- Modify: iOS/Android `Auth401ReplayContractFixtureTests`

- [ ] Add replay-safe `uploadData` and `uploadFile` 401 replay fixture cases.
- [ ] Extend both platform test helpers to build upload tasks and assert replay body equality.
- [ ] For uploadFile, mutate the original source file after first send and assert replay still uses the snapshot.
- [ ] Update fixture manifests.
- [ ] Run both auth 401 replay fixture tests.

### Task 5: iOS Retry-After HTTP-Date Parsing

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/retry-http-status.json` if shared contract coverage is practical
- Mirror fixture and manifest to Android when fixture changes

- [ ] Add tests for whitespace-wrapped HTTP-date and the three HTTP-date formats.
- [ ] Parse using the trimmed header value.
- [ ] Support IMF-fixdate, RFC850, and asctime.
- [ ] Run iOS retry status fixture tests.

### Task 6: iOS Upload Snapshot Predicate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] Add a negative test proving `replaySafe` uploadFile with no replay consumer does not create a snapshot.
- [ ] Change snapshot creation to require an actual replay consumer: transport/status retry or refreshable 401 replay.
- [ ] Run the focused NetworkPipeline test.

### Task 7: Review and Verification

**Files:** all modified files from Tasks 1-6.

- [ ] Run focused Android and iOS tests.
- [ ] Dispatch read-only review agents over Android app, Android core fixtures, iOS core runtime, and parity manifests.
- [ ] Fix any confirmed regression from review.
