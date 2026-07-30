# Network Red-Team Follow-Up Batch 3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the current P1/P2 red-team findings in the dual-platform network/auth runtime and CI gates.

**Architecture:** Keep runtime behavior behind existing APIs. Align iOS with Android for Gemini direct file uploads, align Android cancellation classification with iOS close semantics, and make CI validators reject unreviewed workflow execution surfaces.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/Gradle, Ruby/Bash CI validators, GitHub Actions metadata.

---

### Task 1: iOS Auth Overlapping Public Failure

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] Add a failing XCTest that calls the public no-gate `handleRefreshFailure()` path during an existing pending clear after a newer token generation is stored.
- [ ] Verify the test fails because login-required state is not emitted for the newer generation.
- [ ] In `handleRefreshFailure(failureReportGate:)`, when a pending clear already exists and `reportedFailureGeneration` is nil, capture `await userCore.sessionGeneration()` and add it to the pending clear.
- [ ] Run the focused XCTest.

### Task 2: iOS Gemini File-Backed Direct Upload Replay Policy

**Files:**
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Modify: relevant Gemini request tests under `MavioTests` or package tests

- [ ] Add a failing test that file-backed Gemini direct upload has replay policy `.automatic` and transport retry disabled.
- [ ] Change `directFileUpload(uploadURL:fileURL:)` to stop passing `.replaySafe`.
- [ ] Extend `makeDirectFileUpload` to set `transportRetryPolicy: .disabled` for direct uploads.
- [ ] Run focused Gemini request tests.

### Task 3: iOS CI Workflow Validator Trust Surfaces

**Files:**
- Modify: `Scripts/validate-network-ci-config.rb`
- Modify: `Scripts/validate-network-ci-config-tests.rb` if present, otherwise add/update existing script tests
- Create or modify: `.github/CODEOWNERS`

- [ ] Add validator tests showing extra pinned `uses` actions and duplicate checkout steps fail.
- [ ] Implement per-job allowed `uses` validation and checkout uniqueness/path/ref/repository/order checks.
- [ ] Add CODEOWNERS entries for workflow, network-ci pins, validators, and CODEOWNERS itself.
- [ ] Run validator tests and the validator against current workflows.

### Task 4: Android Auth Close Drain Wrapped Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] Add failing tests for `TokenRefreshCommitError(CancellationException)` and `NetworkError.*(CancellationException)` during close drain.
- [ ] Change `drainFailureForClose()` so unwrapped underlying failures pass through the same cancellation classifier before returning.
- [ ] Run focused TokenRefreshCoordinator tests.

### Task 5: Upload Terminal Progress Cancellation Window

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/*`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add focused tests for cancellation after successful decode but before terminal upload progress.
- [ ] Add a final cancellation check immediately before terminal progress emission on both platforms.
- [ ] Run focused upload progress tests on both platforms.

### Task 6: Gate Truthfulness and Test Stability Hardening

**Files:**
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] Replace or augment name-only critical-test gates with source/behavior guardrails for the current critical tests.
- [ ] Remove wall-clock polling where a notification expectation or deterministic hook can observe state.
- [ ] Expand Android close-stress source audit to catch all `withTimeout(` uses in close/drain stress coverage.
- [ ] Require explicit hardened shell in the Android dependency-verification validator.
- [ ] Run focused script and Gradle tests.

### Task 7: Final Verification and Review

- [ ] Run `git diff --check` for iOS, Android root, and Android network submodule.
- [ ] Run focused iOS and Android test commands from prior tasks.
- [ ] Dispatch subagent review for runtime, CI validator, and test-truthfulness changes.
- [ ] Fix any confirmed review findings.
