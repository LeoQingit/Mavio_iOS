# Network Red-Team Follow-Up Batch 4 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the accepted protected-no-token login-required semantics and the latest P1/P2 hardening findings.

**Architecture:** Keep changes local to existing app/network facades and validators. Runtime behavior is covered through app-level tests; CI trust is covered through local fail-closed validators and CODEOWNERS coverage.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/Gradle, Bash/Ruby validators, GitHub workflow metadata.

---

### Task 1: CI Trust-Root Guards

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [x] Add failing local assertions for missing branch-protection verifier and standalone `mavio-network` trust roots.
- [x] Add CODEOWNERS entries and update validator required path lists.
- [x] Extend branch-protection verifier to require CODEOWNERS review from classic protection or active rulesets.
- [x] Run validator syntax and focused validator tests.

### Task 2: iOS Overlapping Refresh-Failure Race

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [x] Add a failing interleaving test where the second public failure suspends while reading generation and the first clear completes.
- [x] Move active clear accounting before the fallback generation await or otherwise make pending completion impossible during the await.
- [x] Run the focused XCTest.

### Task 3: Protected No-Token Login-Required Parity

**Files:**
- Modify iOS app auth bridge/tests.
- Modify Android app auth bridge/tests.

- [x] Add iOS test: after `clearSession`, a protected/refreshable request without token marks login-required.
- [x] Add Android equivalent.
- [x] Implement minimal app-layer behavior without changing URL/baseURL defenses.
- [x] Run focused iOS and Android app tests.

### Task 4: Cross-Platform Parity Closeout

**Files:**
- Modify Android/iOS network runtime tests and implementation as needed.

- [x] Decide per finding whether to fix or contract: commit-started cancellation, borrowed-client upload close, transient retry classification.
- [x] Add focused tests for chosen semantics.
- [x] Implement minimal runtime/documentation changes.
- [x] Run focused network package/module tests.

### Task 5: Test Trust Hardening

**Files:**
- Modify highest-value source-shape or Gradle guard tests.

- [x] Add fail-closed validator behavior for Android linked-iOS checkout missing under CI.
- [ ] Add Kotlin source-audit parser regression for braces in strings/comments or replace parser with a safer sanitizer.
- [x] Leave large Gradle TestKit coverage/required-test mutation fixtures as explicit residual issue if not completed in this batch.
- [x] Run focused tests and `git diff --check`.
