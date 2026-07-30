# Network Review Remediation Batch 13 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest P2/P3 network review findings with TDD and subagent review.

**Architecture:** Keep public API stable. Harden existing app-auth, CI validator, Gradle smoke, ABI, and profile guard surfaces with narrow behavior tests and fail-closed probes.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit, Gradle Kotlin DSL, Bash/Ruby CI validators, GitHub branch protection API scripts.

---

### Task 1: Android Missing-Token Auth Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`

- [ ] Add a failing test where `beforeMissingCurrentTokenFailureReportForTesting` suspends, the request coroutine is cancelled, and `UserCore.loginRequired()` remains false.
- [ ] Add a failing test where `sessionInvalidationHandler` throws during missing-token reporting and the request still throws `NetworkError.InvalidRequest` with the callback failure suppressed.
- [ ] Add cancellation checkpoint after the hook and route missing-token reporting through a helper that preserves the primary `InvalidRequest`.
- [ ] Add the tests to `requiredAppNetworkingTests`.
- [ ] Run targeted app-networking tests and `requiredAppNetworkingTests`.

### Task 2: CI Trust Gate Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/verify-branch-protection.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/verify-branch-protection-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

- [ ] Add branch-protection tests proving classic `strict=false` and ruleset non-strict update policies fail.
- [ ] Update verifiers to require up-to-date branches for required checks.
- [ ] Add CODEOWNERS validator probes for iOS `Mavio/Networking/**`, `Mavio/Requests/**`, `Mavio/Domain/UserCore.swift` and Android `mavio-app-networking/src/**`.
- [ ] Update CODEOWNERS files and validator required path lists.
- [ ] Run both branch-protection test scripts and CI config validator tests.

### Task 3: iOS Fixture Env Fail-Closed

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml` if current workflow needs explicit env normalization.

- [ ] Add validator assertions that iOS unit and coverage steps do not define `MAVIO_NETWORK_CONTRACT_FIXTURES`.
- [ ] Add a self-probe or existing validator check that fails if the env appears on those steps.
- [ ] Run `ruby Scripts/validate-network-ci-config.rb` and record expected dirty-tree failure if the workspace is dirty.

### Task 4: Android Test-Gate Truthfulness

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingSourceAuditTest.kt`

- [ ] Add helpers that extract the required test map block and assert display names are inside that block.
- [ ] Update network and app-networking smoke tests to use map-block membership, not global source membership.
- [ ] Extend OkHttp source audit to reject direct `okhttp3.` references in production app source.
- [ ] Run targeted smoke/source-audit tests.

### Task 5: Android Core Java ABI Hooks

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`

- [ ] Add ABI regression test proving `TokenRefreshCoordinator.testing`, `OkHttpNetworkTransport.testing`, `defaultOwnedClient...ForTesting`, and `TestingHooks` are not Java-callable.
- [ ] Add `@JvmSynthetic` and visibility refinements needed to pass the ABI test while keeping Kotlin tests compiling.
- [ ] Run targeted source contract tests and representative transport/auth tests.

### Task 6: Android Debug Profile Release Guard

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: stale design docs only if they claim debug is DI-only.

- [ ] Add a Gradle smoke assertion that release/publish/check gate rejects `mavio.appNetworkProfile=debug` for release-oriented tasks.
- [ ] Implement the minimal Gradle fail-closed guard while preserving local debug test use.
- [ ] Update docs to state debug profile is local-only and release gates reject it.
- [ ] Run targeted Gradle smoke tests.

### Task 7: Final Verification and Review

**Files:**
- No direct code ownership; verification only.

- [ ] Run targeted Android tests for modified modules.
- [ ] Run iOS validator/script tests where possible.
- [ ] Dispatch subagent spec compliance review.
- [ ] Dispatch subagent code quality review.
- [ ] Record any environment-only blockers separately from code failures.
