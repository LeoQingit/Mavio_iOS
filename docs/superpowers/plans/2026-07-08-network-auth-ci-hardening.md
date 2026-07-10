# Network Auth and CI Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the remaining auth invalidation, auth parity, Gradle validator, and auth-401 fixture gaps without expanding the public network API.

**Architecture:** Keep fixes local to existing seams: `UserCore`/`ContentView` for app invalidation, Android `EndpointPipeline` and `TokenRefreshCoordinator` for auth runtime behavior, the Gradle validator script for CI trust, and the existing shared fixture harness for parity. Each change is covered by a failing test before production code changes.

**Tech Stack:** Swift/XCTest/SwiftUI, Kotlin/JUnit/coroutines test, Bash/Ruby validator scripts, JSON shared contract fixtures.

---

### Task 1: iOS Login Invalidation Signal

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Domain/UserCore.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/App/ContentView.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] Write a failing XCTest that observes `UserCore.loginRequiredNotification`, calls `UserCore.shared.setLoginVC()` on the main actor, and expects one notification.
- [ ] Implement `UserCore.loginRequiredNotification` and post it from `setLoginVC()`.
- [ ] Update `ContentView` to switch from the wiring host view to a login-required view when the notification is received.
- [ ] Run the targeted iOS app test.

### Task 2: Android Commit Unauthorized Notification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [ ] Write a failing test proving proactive commit-stage `NetworkError.Unauthorized` reports refresh failure once and sends no stale request.
- [ ] Route commit-stage failures through `shouldNotifyRefreshFailure(error)` before throwing.
- [ ] Run the targeted Android pipeline test.

### Task 3: Android Reentrant Close Drain Specific Flight

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`

- [ ] Write a failing test where close skips a reentrant flight while another scope completes later; close must not complete until the skipped flight completes.
- [ ] Track skipped flight identity during drain and finish reentrant close only when that flight completes.
- [ ] Run the targeted Android coordinator test.

### Task 4: Android Gradle Validator Wrapped Invocation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`

- [ ] Add a failing validator test with `bash -c './gradlew --dependency-verification off ...'` before the approved command.
- [ ] Reject executable lines containing `gradlew` unless they are part of the accepted direct `./gradlew ...` command.
- [ ] Run the validator tests.

### Task 5: Shared Auth-401 Proactive Failure Fixture

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/auth-401-replay.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/Auth401ReplayContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/Auth401ReplayContractFixtureTest.kt`

- [ ] Add a fixture case for proactive refresh failure before any request.
- [ ] Extend both fixture auth-session stubs to read `proactiveRefreshFailure`.
- [ ] Run both shared fixture tests.

### Task 6: Verification and Review

**Files:**
- No production file changes expected.

- [ ] Run targeted iOS and Android tests from Tasks 1-5.
- [ ] Run available validators affected by this batch.
- [ ] Dispatch review agents for iOS behavior, Android auth behavior, validator hardening, and fixture parity.
- [ ] Fix any confirmed review findings.
