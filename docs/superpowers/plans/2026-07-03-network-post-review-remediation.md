# Network Post-Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Fix the post-review runtime, secret-handling, CI, contract, and test-hardening findings without reopening deferred URL input-defense work.

**Architecture:** Keep the existing endpoint pipeline and contract-fixture model. Add lifecycle checks and secret redaction as narrow internal helpers, and make fixtures encode cross-platform invariants rather than platform-specific implementation details.

**Tech Stack:** SwiftPM/XCTest, Bash, Kotlin/JUnit, Gradle/AGP, OkHttp, shared JSON contract fixtures.

---

### Task 1: iOS Close Gates Retry And Replay

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Write tests where `close()` during transport retry sleep, HTTP retry sleep, and auth replay prevents the next network attempt.
- [x] Run the focused tests and confirm they fail before implementation.
- [x] Inject an `ensureClientOpen` closure into `EndpointPipeline`.
- [x] Call it before prepare/perform and before each recursive retry/replay.
- [x] Re-run focused tests until green.

### Task 2: Secret-Safe Real Backend Runners

**Files:**
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Scripts/run-real-backend-tests.sh`
- Modify: `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Test: `MavioTests/RealBackendLifecycleTests.swift`

- [x] Add shell tests/smokes for missing verification code and timeout command redaction.
- [x] Make `run-real-backend-tests.sh` resolve base URL and verification code with shared precedence.
- [x] Inject the resolved verification code into simulator/XCTest via `SIMCTL_CHILD_MAVIO_TEST_VERIFICATION_CODE` and launchctl without printing it.
- [x] Redact secret env assignments and Android instrumentation secret names in timeout command output.
- [x] Make iOS smoke tool fail closed unless default code is explicitly opted in.

### Task 3: Android Secret And Gradle Reproducibility

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/settings.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/gradle/wrapper/gradle-wrapper.properties`
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: `Scripts/run-network-coverage.sh`
- Modify: `Scripts/run-cross-platform-network-tests.sh`

- [x] Replace instrumentation verification-code runner argument with a device-local secret file path.
- [x] Push/delete the secret file from the cross-platform runner.
- [x] Pass shared fixture paths as Gradle system/project properties in addition to env.
- [x] Normalize Kotlin plugin versions and standalone network wrapper/settings to match lockfiles.
- [x] Centralize JDK >=17 discovery behavior in scripts.

### Task 4: Runtime Fixture Contract Hardening

**Files:**
- Modify: `NetworkContractFixtures/upload-progress.json`
- Modify: `NetworkContractFixtures/upload-timeout-profile.json`
- Modify: `NetworkContractFixtures/http-status-error-body.json`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`
- Modify: both `ContractFixtureLoaderTest` files

- [x] Change upload progress contract from exact arrays to invariants.
- [x] Add Mavio 401 unauthorized cases.
- [x] Rename/split timeout profile platform behavior flags.
- [x] Align loader smoke counts or assert shared case names.
- [x] Ensure iOS HTTP-status fixture tests go through `NetworkClient.send`.

### Task 5: Test Stability And API Semantics

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendAccountTest.kt`
- Modify: `MavioTests/RealBackendLifecycleTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`

- [x] Strengthen iOS progress queue and queued terminal assertions.
- [x] Remove Android cancellation-test timing dependency and clean up injected OkHttpClient.
- [x] Assert exact missing-verification-code failures.
- [x] Clarify borrowed close semantics for dedicated upload sessions.
- [x] Hide Android test-only transient exception from the public API.

### Task 6: Sensitive Write Retry Policy

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioVerificationApi.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`

- [x] Add tests that sensitive one-time-code/password/invite/delete endpoints keep 401 replay eligibility but do not opt into transient transport/http retry.
- [x] Set those endpoints to `.disabled` / `Disabled` transport retry.
- [x] Keep lower-risk profile update behavior unchanged unless tests show it carries sensitive one-time material.

### Task 7: Verification And Review

- [x] Run focused SwiftPM tests for lifecycle, fixtures, progress, and endpoint policy.
- [x] Run focused Android JVM tests for transport, fixtures, real-backend config, and endpoint policy.
- [x] Run shell syntax/config checks.
- [x] Dispatch read-only subagents for iOS runtime, Android runtime, CI/secret, and cross-platform parity review.
