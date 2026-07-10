# Network Red Team Remediation Batch 8 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest review findings while preserving the existing network framework contracts and accepted deferrals.

**Architecture:** Keep changes localized to existing validators, app auth wiring, and focused behavior tests. Prefer observable behavior checks over broad source-token tests. Preserve public API unless an app-layer observable signal already fits existing patterns.

**Tech Stack:** Swift/XCTest/SwiftPM/Xcode, Kotlin/JUnit/Gradle, Bash/Ruby CI validators.

---

### Task 1: iOS Upload Progress Contract

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Update tests that still expect no initial progress to expect the accepted `0.0` event when a progress callback is installed.
- [x] Preserve cancellation rule that terminal `1.0` is not emitted on cancellation/failure.
- [x] Run `swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`.

### Task 2: Android CI Trust Gate Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [x] Add an Android-side remote branch-protection verification step that fails closed when the read token is absent.
- [x] Require hardened shell for early dependency-verification and fixture validator steps.
- [x] Add validator probes that fail if those steps are conditional, continue-on-error, or use default shell.
- [x] Run Android validator tests with Homebrew OpenJDK 17.

### Task 3: Android Auth Invalidation Observable Signal

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [x] Add a minimal observable login-required state mechanism using existing Kotlin primitives.
- [x] Make default shared auth invalidation update that signal without forcing callers to pass a handler.
- [x] Keep custom handler support.
- [x] Run app-networking targeted tests.

### Task 4: Required Test Signal Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`

- [x] Tighten iOS source guards to method-local bodies where behavior tests cannot be practical.
- [x] Add/strengthen app integration tests that drive `MavioAPIClient.send(...)` through terminal auth failure.
- [x] Tighten Android app-networking smoke checks to method-local bodies or replace token checks with runtime assertions.
- [x] Run required iOS Xcode tests and Android app-networking tests.

### Task 5: Android Retry/Auth Edge Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RetryHttpStatusContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify if required: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [x] Assert retry HTTP status pipeline preserves body and upload payload across retry.
- [x] Add failing oversized 401 terminal auth failure test.
- [x] If the oversized test fails, report auth failure before response-size failure escapes.
- [x] Run targeted `:mavio-network:test`.

### Task 6: Final Verification and Review

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-09-network-red-team-remediation-batch-8.md`

- [x] Run syntax checks and `git diff --check` across iOS, Android parent, and Android network module.
- [x] Run targeted Swift/Xcode/Gradle commands from earlier tasks.
- [x] Dispatch final review agents for iOS runtime, Android runtime, CI trust, and test quality.
- [x] Mark the batch issue complete only after verification evidence is collected.
