# Network Review Remediation Batch 16 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix accepted batch-16 review findings around Android sign-out parity, fixture schema parity, CI trust roots, and governance docs.

**Architecture:** Keep changes narrow and test-first. Runtime behavior changes are limited to Android high-level sign-out parity; fixture and CI changes are fail-closed test/validator hardening. Full validator success is not claimed while the local worktrees remain dirty or cross-repo pins are stale.

**Tech Stack:** Kotlin/JUnit/Gradle, Swift/XCTest/SwiftPM, Bash/Ruby CI validators, local markdown issue tracker.

---

### Task 1: Android High-Level Sign-Out Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] Add failing tests for successful sign-out clearing the matching local session and marking login-required.
- [ ] Add failing test for already-unauthorized sign-out still clearing the matching local session.
- [ ] Add failing test for sign-out preserving a newer login.
- [ ] Implement `MavioAPIClient.signOut()` using captured session generation and `MavioAuthApi.signOut()`.
- [ ] Run targeted Android app-networking tests.

### Task 2: Fixture Schema Parity

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoader.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`

- [ ] Add iOS failing test for unknown deeper nested fixture metadata keys.
- [ ] Make iOS fixture schema validation recursive for nested objects and object arrays.
- [ ] Add Android failing tests for unknown envelope, case, nested object, and object-array keys.
- [ ] Implement Android fixture schema validation matching iOS fail-closed intent.
- [ ] Run targeted iOS and Android fixture tests.

### Task 3: CI Trust-Root Hardening

**Files:**
- Modify: `.github/CODEOWNERS`
- Modify: `.github/workflows/network-unit.yml`
- Modify: `.github/workflows/network-real-backend.yml`
- Modify: `Scripts/validate-network-ci-config.rb`
- Modify: `Scripts/verify-branch-protection.sh`
- Test: `Scripts/verify-branch-protection-tests.sh`

- [ ] Add failing validator/probe coverage requiring `Tools/MavioBackendSmoke` CODEOWNERS protection.
- [ ] Add `Tools/MavioBackendSmoke` to CODEOWNERS and branch-protection required paths.
- [ ] Add Android dependency-verification validator steps before Android Gradle execution in iOS workflows.
- [ ] Update iOS CI validator to require those steps and ordering.
- [ ] Run shell/Ruby validator checks, expecting dirty-tree guard at the end in this workspace.

### Task 4: Docs And Issue Metadata

**Files:**
- Modify: `docs/network-review/README.md`
- Modify: `docs/superpowers/issues/2026-07-09-network-review-remediation-batch-15.md`
- Modify/Create: `docs/superpowers/issues/*.md`

- [ ] Add explicit caveats for dirty-tree and stale-pin validator blockers.
- [ ] Add accepted-risk/deferred-policy issues for transport retry proactive-refresh amplification and HTTP retained-body policy.
- [ ] Normalize noncanonical active statuses to canonical triage states.
- [ ] Run local issue metadata status check.

### Task 5: Final Verification And Review

**Files:**
- All changed files.

- [ ] Run targeted Android sign-out and fixture tests.
- [ ] Run targeted iOS fixture tests.
- [ ] Run iOS script syntax/Ruby validator checks and record dirty-tree guard as expected if reached.
- [ ] Dispatch subagent review for auth parity, fixture parity, CI trust, and docs governance.
- [ ] Fix review findings or document explicit deferrals.
