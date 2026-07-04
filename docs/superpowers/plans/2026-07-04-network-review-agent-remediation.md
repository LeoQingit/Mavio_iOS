# Network Review Agent Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve the actionable multi-agent review findings while preserving the standing deferral for URL/host/path/baseURL input-defense work.

**Architecture:** Use focused TDD slices in the existing collector, progress, retry-budget, and real-backend diagnostic boundaries. Keep public APIs unchanged unless internal transport payloads need extra internal metadata.

**Tech Stack:** Swift/XCTest/SPM, Kotlin/JVM/Gradle/OkHttp, bash CI scripts, local markdown issue tracker.

---

### Task 1: Submission Boundary

**Files:**
- Modify staging only across `/Users/leoqin/Developer/Mavio/mavio_ios`, `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`, `/Users/leoqin/Developer/Mavio/mavio_android`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- [ ] Stage source files required by staged tests in each submodule.
- [ ] Stage wrapper/workflow/script files required by validators.
- [ ] Record that parent gitlink staging requires committed submodule SHAs.

### Task 2: Real-Backend Diagnostic Privacy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify/Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleReporterTest.kt`

- [ ] Add failing tests for nested profile-email mismatch descriptions.
- [ ] Replace raw email output with account username/log identifier.
- [ ] Remove uploaded-log baseURL disclosure where not required for debugging.
- [ ] Run iOS smoke and Android reporter tests.

### Task 3: Android Backend Summary Streaming

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/NetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/ResponseBodyCollector.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointFailureClassifier.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add failing collector/pipeline tests for backend `msg` after retained cap.
- [ ] Add an internal UTF-8 chunk-aware scanner equivalent to iOS behavior.
- [ ] Carry internal backend summary through `CollectedHttpResponse`.
- [ ] Run focused tests and `:mavio-network:check`.

### Task 4: Upload Progress Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] Add failing test where intermediate progress throws `CancellationException`.
- [ ] Re-throw `CancellationException`, keep non-cancellation callback errors best-effort.
- [ ] Run focused upload progress tests.

### Task 5: Retry Budget Exhaustion

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test existing retry-budget suites on both platforms.

- [ ] Add failing tests for retry/replay budget reaching zero between retry decision and request preparation.
- [ ] Distinguish no deadline from exhausted deadline.
- [ ] Run focused retry tests and full package/check tests.

### Task 6: Final Multi-Agent Review

- [ ] Run full verification commands.
- [ ] Dispatch read-only reviewers for runtime, parity, security, and CI boundary.
- [ ] Fix any valid P0/P1 findings.
