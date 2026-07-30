# Network Review Remediation Batch 10 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close four accepted network review findings while preserving current parity policy decisions.

**Architecture:** Keep changes narrow. Android auth wrapper forwards existing delegate capabilities. CI/test guard changes update existing scripts and smoke tests. iOS retry coverage adds one behavior test without changing retry logic.

**Tech Stack:** Swift/XCTest, Bash/Ruby CI scripts, Kotlin/JUnit/Gradle.

---

### Task 1: Android borrowed custom auth gate forwarding

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] Add a failing test proving `Dependencies.production(authSession:)` preserves `TokenRefreshFailureReportGate` for a delegate implementing `AuthSessionRefreshFailureContextHandler`.
- [ ] Implement `AuthSessionRefreshFailureContextHandler` on `BorrowedCustomAuthSessionOwner`.
- [ ] Forward `handleRefreshFailure(failureReportGate)` to the delegate when supported; otherwise keep existing fallback.
- [ ] Run the targeted Gradle test.

### Task 2: iOS app required XCTest guard synchronization

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Add every required `NetworkWiringTests` name from `IOS_APP_NETWORK_WIRING_REQUIRED_TESTS` to both runtime guards.
- [ ] Ensure the config validator checks for the updated runtime guard names.
- [ ] Run Ruby syntax/static verification.

### Task 3: Android CI validator hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [ ] Add a failing script test for root `gradle.lockfile` dirty drift.
- [ ] Add root `gradle.lockfile` to the dirty guard path list.
- [ ] Add explicit `--dependency-verification strict` to standalone Gradle probes.
- [ ] Run validator tests.

### Task 4: iOS composite retry behavior coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md` only if test evidence changes the wording.

- [ ] Add a failing iOS test for `503 -> 401 -> transient failure` that verifies bounded attempts and no extra retry.
- [ ] Implement no production code unless the test reveals a behavior bug.
- [ ] Run the targeted SwiftPM test.

### Task 5: Verification and review

- [ ] Run `git diff --check` in both repos.
- [ ] Run targeted Android app-networking test and check task.
- [ ] Run Android validator tests.
- [ ] Run targeted iOS SwiftPM retry test.
- [ ] Run iOS script static checks.
- [ ] Dispatch read-only review agents for the touched areas.
