# Network Red-Team Remediation Batch 9 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the accepted batch-9 red-team findings across iOS and Android network/auth runtime and CI trust.

**Architecture:** Keep the fixes narrow and behavior-driven. CI trust hardening stays in scripts/tests; auth semantics stay in app adapters and coordinator-facing tests; runtime progress/retry changes stay in the Android network package.

**Tech Stack:** Swift/XCTest, Ruby/Bash CI validators, Kotlin/JUnit/coroutines, Gradle.

---

### Task 1: iOS Branch Protection And Trust Roots

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection.sh`
- Create/modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Add a failing mocked `gh` test proving `evaluate` rulesets do not satisfy required checks or code-owner review.
- [ ] Change ruleset jq filters to require `enforcement == "active"`.
- [ ] Wire iOS branch-protection tests into the ci-config workflow/validator.
- [ ] Add CODEOWNERS and validator coverage for `Mavio.xcodeproj/**`, `.gitmodules`, and `Packages/MavioNetwork`.
- [ ] Run `bash Scripts/verify-branch-protection-tests.sh` and `ruby Scripts/validate-network-ci-config.rb`.

### Task 2: Production Refresh-Client Invalidation Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] Add iOS behavior coverage that exercises the default production refresh-client path and proves terminal refresh failure sets login-required.
- [ ] Add Android behavior coverage for the same default production refresh-client path.
- [ ] Keep existing direct coordinator tests as smaller unit coverage.
- [ ] Run the targeted iOS XCTest and Android app-networking test.

### Task 3: App Session Terminal State Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Domain/UserCore.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] Add iOS behavior coverage for production terminal clear/logout requiring login while preserving reset helpers.
- [ ] Add Android behavior coverage proving `loginRequired=true` with an old token does not return that token.
- [ ] Implement minimal app-level semantics without widening public framework APIs.
- [ ] Run targeted iOS and Android tests.

### Task 4: Android Upload Initial Progress Best-Effort

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add a failing test where upload progress throws on initial `0.0` and transport still executes.
- [ ] Keep cancellation exceptions propagating.
- [ ] Implement best-effort handling for initial progress.
- [ ] Run targeted network package tests.

### Task 5: Android Terminal Refresh Failure Retry Classification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] Add or update a test proving terminal `Unauthorized` refresh failure is not retried three times.
- [ ] Keep transient/unknown refresh error fallback policy unchanged.
- [ ] Implement minimal classification to fail terminal auth errors immediately.
- [ ] Run targeted network package tests.

### Task 6: Final Verification And Review

**Files:**
- No production files unless review finds a defect.

- [ ] Run iOS targeted tests and CI validator tests.
- [ ] Run Android targeted tests for app-networking and mavio-network.
- [ ] Run `git diff --check` in both repos.
- [ ] Dispatch final read-only review agents for CI trust, auth/session semantics, and Android runtime callback/retry behavior.
