# Network Red-Team Remediation Batch 5 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the latest P1/P2 network/auth runtime and CI/test-gate findings.

**Architecture:** Keep runtime changes inside existing auth coordinators, endpoint pipeline, and validators. Add behavior tests before code changes; prefer exact contract tests over source-shape checks where practical.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/Gradle, Bash/Ruby validators, GitHub Actions metadata.

---

### Task 1: Android Workflow Validator Exact Shape

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [x] Add failing validator probes for duplicate allowlisted step names in `android-network-ci-configuration` and `android-network-unit`.
- [x] Change workflow validation to require exact ordered step-name arrays and uniqueness.
- [x] Validate each allowed step's expected `run` or `uses`, `shell`, `env`, and absence of unexpected mutable keys.
- [x] Run `bash Scripts/validate-network-ci-config-tests.sh`.

### Task 2: Android Shared Auth Invalidation Entry Point

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [x] Add failing shared-path test proving `configureShared` can install a session invalidation handler and terminal refresh failure calls it.
- [x] Add optional `sessionInvalidationHandler` parameter to shared configuration entry points that build production dependencies.
- [x] Keep default no-op handler; `UserCore` remains the internal durable login-required state.
- [x] Run focused `MavioAPIClientTest`.

### Task 3: No-Token Auth Generation Parity And Idempotency

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Domain/UserCore.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [x] Add iOS and Android tests proving repeated no-token protected access emits one invalidation and does not advance generation after login-required is already true.
- [x] Add Android test matching iOS stale no-token observation: if a new token appears before failure report, keep the new token and do not mark login-required.
- [x] Extend snapshots or clear helpers with login-required state where needed.
- [x] Make no-token handling idempotent while login-required is already true.
- [x] Run focused iOS XCTest and Android app-networking tests.

### Task 4: Terminal Auth Failure And Cancellation Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [x] Add Android test for protected 401 at retry budget exhaustion reporting auth failure.
- [x] Preserve no-replay budget semantics while notifying auth failure once.
- [x] Add iOS tests for `cancelledAfterFailure` mapping and commit-started waiter cancellation reporting.
- [x] Implement minimal cancellation/reporting adjustments.
- [x] Run focused Android network and iOS package tests.

### Task 5: CI/Test Gate Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`

- [x] Add CODEOWNERS parser probes proving commented and ownerless required rules do not count.
- [x] Add dirty-iOS-fixture validator probe.
- [x] Parse CODEOWNERS non-comment rules and require valid owners on Android and iOS.
- [x] Add exact required-test execution gate for Android core network critical tests.
- [x] Expand SourceContractAudit raw transport fixture to cover Kotlin modifiers and annotations.
- [x] Run validator tests, SourceContractAudit, and focused Gradle check.

### Task 6: Upload Snapshot Cleanup And Docs

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-08-network-red-team-followup-batch-4.md`

- [x] Add test for stale current-process upload replay snapshot cleanup when no active lease remains.
- [x] Track active snapshots by in-memory lease or allow stale current-process marker cleanup when safe.
- [x] Document protected no-token login-required parity in Android contract docs.
- [x] Reviewed batch-4 parent status and kept residual issues linked in its existing completion notes.
- [x] Run focused cleanup tests and doc diff review.

### Task 7: Final Review And Verification

- [x] Run `git diff --check` in iOS root, iOS `Packages/MavioNetwork`, Android root, and Android `mavio-network`.
- [x] Run focused tests from Tasks 1-6.
- [x] Run subagent spec/code-quality review over the completed batch.
- [x] Fix confirmed review findings.

Verification notes:
- Android validator: `bash Scripts/validate-network-ci-config-tests.sh` passed, including commented and ownerless CODEOWNERS probes.
- iOS validator: `ruby Scripts/validate-network-ci-config.rb` reached and passed the CODEOWNERS parser guard, then stopped at the intentional dirty-tree gate because this working tree contains local network changes.
- Runtime gates: Android app focused auth tests, Android `:requiredNetworkTests`, and focused iOS package auth/cancellation tests passed.
