# Network Review Final Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the actionable July 4 follow-up review findings without expanding into deferred URL/baseURL input-defense work.

**Architecture:** Keep each fix in the existing owning module. Runtime parity changes stay in pipeline/auth code; test-runner hardening stays in scripts and smoke tests; fixture hardening stays in fixture loader tests and docs; large body-copy refactor is tracked separately.

**Tech Stack:** Swift/XCTest/SwiftPM, Kotlin/JUnit/Gradle/OkHttp, Bash, Ruby validator, GitHub Actions.

---

### Task 1: Android 401 Replay Budget Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Change the exhausted-budget 401 test to expect no `ForceRefresh`.
- [ ] Run the focused test and confirm it fails.
- [ ] Check `canStartRetryAttempt(logicalDeadlineNanos)` before `retryDecisionAfterUnauthorized`.
- [ ] Run the focused test and confirm it passes.

### Task 2: Real-Backend Runner Must Fail When Tests Skip

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Add fail-hard post-checks for iOS XCTest and Android Gradle XML results.
- [ ] Add validator assertions so future script changes cannot remove the checks.
- [ ] Run validator and shell syntax checks.

### Task 3: Real-Backend Smoke Robustness

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`

- [ ] Add a failing test proving username includes a UUID-derived suffix.
- [ ] Update smoke disposable username generation.
- [ ] Add cleanup failure as suppressed/attached diagnostic to the thrown smoke failure.
- [ ] Run focused smoke tests.

### Task 4: Fixture Guards And Docs

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify docs as needed.

- [ ] Raise iOS retry-idempotency minimum case count to 5.
- [ ] Ensure Android standalone CI uses a real shared fixture checkout or explicit mirror freshness check.
- [ ] Clarify retry HTTP status fixture is a policy fixture unless a pipeline fixture is added.
- [ ] Run fixture loader tests.

### Task 5: Diagnostics Behavior

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify iOS decoder/collector tests and code as needed.

- [ ] Stop logging raw `backend.code`; record bounded presence/category only.
- [ ] Notify refresh failure for custom proactive refresh exceptions.
- [ ] Add iOS diagnostics metadata for empty decoder invalid responses.
- [ ] Add iOS early cap behavior for known oversized diagnostic responses.
- [ ] Run focused diagnostics tests.

### Task 6: Deferred Response Body Ownership Issue

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-04-android-response-body-copy-ownership.md`

- [ ] Create issue for Android response body ownership/copy reduction.
- [ ] Include acceptance criteria requiring benchmarks or allocation-sensitive tests.

### Task 7: Final Review

- [ ] Run focused SwiftPM tests.
- [ ] Run focused Android Gradle tests.
- [ ] Run script validators and `bash -n`.
- [ ] Run `git diff --check` in iOS, Android parent, and Android network.
- [ ] Dispatch read-only review agents for parity/runtime/CI.
