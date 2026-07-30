# Network Review P1/P2 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable P1/P2 network review findings while preserving the explicit URL/baseURL input-defense deferral.

**Architecture:** Implement narrow vertical slices: real-backend secret handoff, Android runtime retry/fatal behavior, CI gate hardening, and fixture fail-hard tests. Each slice adds a failing test or validator assertion first, then the minimal implementation.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/Gradle, Bash, Ruby workflow validator, local markdown issues.

---

### Task 1: Real-Backend Secret File Handoff

**Files:**
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Scripts/run-real-backend-tests.sh`
- Modify: `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendAccountTest.kt`
- Modify: `Scripts/validate-network-ci-config.rb`

- [ ] Add failing tests for `MAVIO_TEST_VERIFICATION_CODE_FILE` and `MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE` in iOS smoke and Android test support.
- [ ] Update smoke configuration loaders to read file paths before raw env secrets.
- [ ] Update cross-platform runner to create one local temp secret file, pass only file paths to CLI/JVM/device phases, and run phases with raw secret env vars unset.
- [ ] Keep cleanup traps simple and deterministic; remove temp files on normal returns and failures.
- [ ] Add validator assertions that child phase env blocks do not pass raw verification-code variables.
- [ ] Run iOS BackendSmoke tests, Android real-backend account tests, shell syntax, and CI validator.

### Task 2: Android Retry, Replay, and Fatal Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendAccountTest.kt`

- [ ] Add failing test proving automatic retry does not retry when replay rules disallow replay.
- [ ] Add failing test proving 401 replay does not start when logical budget is exhausted.
- [ ] Add failing test proving retry call timeout is clamped to remaining logical budget.
- [ ] Change automatic retry to use `EndpointReplayRules.allowsReplay(endpoint)`.
- [ ] Gate 401 replay on remaining logical budget and pass clamped per-call timeout to transport.
- [ ] Preserve fatal `Error` as primary in close aggregation and rethrow `Error` from real-backend lifecycle `step`.
- [ ] Run focused Android tests.

### Task 3: CI Gate Hardening

**Files:**
- Modify: `.github/workflows/network-real-backend.yml`
- Modify: `.github/workflows/network-unit.yml`
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: `Scripts/run-network-coverage.sh`
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Scripts/validate-network-ci-config.rb`

- [ ] Add validator assertions for real-backend workflow config validation.
- [ ] Make network unit and cross-platform runners fail when every platform test phase is skipped.
- [ ] Replace coverage fixed `sleep 2` cleanup with validated configurable grace.
- [ ] Add validator assertions for coverage cleanup and all-skip guards.
- [ ] Run Ruby validator, shell syntax, and skip-mode probes.

### Task 4: Fixture Fail-Hard and Failure-Type Tests

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/HeaderPolicyContractFixtureTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/HeaderPolicyContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`

- [ ] Make header method/auth/task parsing throw on unknown values.
- [ ] Make upload-progress outcome parsing throw on unknown values.
- [ ] Strengthen upload-progress expected-error assertions to validate cancellation, HTTP failure, and decode failure categories.
- [ ] Run focused iOS and Android fixture tests.

### Task 5: Blocked/API Decision Tracking

**Files:**
- Create or update local issues under `docs/superpowers/issues/`

- [ ] Track Android auth ownership as blocked-needs-api-decision.
- [ ] Confirm existing blocked issues remain accurate for iOS auth close/drain, raw iOS URLSession API parity, backend streaming summary, Android publication, and URL/baseURL input-defense.
- [ ] Do not silently change public API for those items in this batch.
