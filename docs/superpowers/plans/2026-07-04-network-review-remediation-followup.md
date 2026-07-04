# Network Review Remediation Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable July 4 review findings while keeping API/governance decisions tracked separately.

**Architecture:** Use narrow vertical slices. CI/test-infra changes stay in scripts and test support; runtime retry parity is implemented through existing pipeline/session configuration paths; contract fixture schema changes stay in shared fixtures and Android bundled copies.

**Tech Stack:** Swift/XCTest/SwiftPM, Kotlin/JUnit/Gradle/OkHttp, Bash, Ruby validator, GitHub Actions.

---

### Task A: CI And Real-Backend Test Infrastructure

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`

- [x] Add Android checkout to the `network-unit` `ci-config` job before running `ruby Scripts/validate-network-ci-config.rb`.
- [x] Update the validator to assert the `ci-config` job has the Android checkout before validation.
- [x] Add per-call cleanup of timeout stdout/stderr temp files in both real-backend timeout helpers.
- [x] Run Android lifecycle cleanup under `NonCancellable`.
- [x] Give Android JVM/instrumentation real-backend tests explicit long `runTest(timeout = ...)` budgets.
- [x] Forward and read `MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE` for direct Android instrumentation.
- [x] Make emulator cleanup bounded: `adb emu kill`, wait, then process fallback.
- [x] Track iOS simulators created by the runner and delete them during cleanup.
- [x] Verify with `ruby Scripts/validate-network-ci-config.rb`, `bash -n`, and focused Android tests.

### Task B: iOS Retry Budget And Automatic Replay-Safe Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RetryIdempotencyContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/retry-idempotency.json`

- [x] Add a failing test proving an iOS retry attempt gets a capped timeout based on remaining budget.
- [x] Implement retry/replay session configuration capping for remaining logical budget.
- [x] Change iOS automatic transport retry to use endpoint replay rules.
- [x] Add shared fixture coverage for `.automatic + .replaySafe`.
- [x] Verify with focused iOS retry and fixture tests.

### Task C: Android Fixture And Parity Follow-up

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures/upload-progress.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RetryIdempotencyContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] Synchronize bundled `upload-progress.json` with the shared fixture schema.
- [x] Add or update a bundled-fixture parity test so stale bundled resources fail before runtime fixture interpretation.
- [x] Add Android shared fixture coverage for `.automatic + .replaySafe`.
- [x] Verify with Android fixture and retry tests.

### Task D: Deferred Issue Tracking

**Files:**
- Create/modify local markdown issues under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`.

- [x] Create or refresh issue for Gradle dependency verification metadata.
- [x] Create or refresh issue for source-controlled Android SHA pin.
- [x] Create issue for parent-process disposable-account cleanup after process-level timeout.
- [x] Create issue for Android public retained response-body API exposure.
- [x] Confirm existing Android auth ownership and iOS raw transport API decision issues remain blocked.

### Task E: Final Review

- [x] Run focused iOS tests.
- [x] Run focused Android tests.
- [x] Run `ruby Scripts/validate-network-ci-config.rb`.
- [x] Run `bash -n` for modified shell scripts.
- [x] Run `git diff --check` in iOS, Android parent, and Android network module.
- [x] Dispatch read-only review agents for CI/test-infra, iOS retry, Android parity, and security/API tracking.
