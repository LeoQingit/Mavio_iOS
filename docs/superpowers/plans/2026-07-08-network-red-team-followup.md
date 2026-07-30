# Network Red-Team Follow-Up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest red-team P1 findings in auth invalidation and CI/test trust while preserving existing public APIs and iOS/Android parity.

**Architecture:** Split work into disjoint vertical slices: Android app-auth invalidation, iOS app-auth invalidation, CI validator false-green hardening, and final test-trust verification. Runtime fixes stay inside existing app coordinator/session seams; validator fixes extend existing self-probes rather than adding a new CI system.

**Tech Stack:** Swift/XCTest/Swift Concurrency, Kotlin/JUnit/coroutines, Bash/Ruby validators, GitHub Actions YAML.

---

## File Structure

- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`: Android atomic clear-generation API.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`: Android terminal invalidation finalization.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`: Android race and completion tests.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`: iOS invalidation attempt gating.
- `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`: iOS regression tests if no narrower coordinator suite exists.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`: iOS workflow validator self-probes and policy checks.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`: iOS coverage runner `Pathname` require and execution proof if needed.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`: Android workflow ordering and dirty path checks.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`: Android Gradle invocation/env hardening.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`: Android validator red-team fixtures.

## Tasks

### Task 1: Android Atomic Auth Invalidation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] Add a failing test where terminal refresh failure clears generation `N`, a new session is stored before invalidation marking, and the old failure cannot mark the new session login-required.
- [ ] Add a failing test where downstream invalidation throws or is cancelled after pending clear detaches, and all waiters still resume.
- [ ] Add `clearSessionIfSessionGenerationReturningCurrentGeneration(expected): Long?` to the Android app session store seam and test fakes.
- [ ] Use the returned generation for `setLoginVCIfSessionGeneration`.
- [ ] Complete pending clear in `finally` under non-cancellable cleanup.
- [ ] Run targeted `mavio-app-networking` tests.

### Task 2: iOS Auth Invalidation Attempt Gating

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] Add a failing XCTest for a stale generation invalidation attempt followed by a newer cleared generation; final state must still become login-required.
- [ ] Move the attempted-invalidation guard so it is recorded only after `setLoginVCIfSessionGeneration` succeeds, or record/latest-finalize by cleared generation.
- [ ] Preserve existing notification and UI semantics.
- [ ] Run targeted iOS tests.

### Task 3: iOS CI Validator False-Green Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`

- [ ] Add validator self-probes for required job-level `continue-on-error`.
- [ ] Reject job-level `continue-on-error` on required network jobs.
- [ ] Add validator self-probes for `PATH`, `BASH_ENV`, `GITHUB_ENV`, and `MAVIO_ANDROID_REPO` poisoning around Android runner steps.
- [ ] Reject dangerous env keys and unapproved Android repo overrides in required jobs and runner steps.
- [ ] Add `Pathname` require to the coverage runner if absent and cover the repo-root branch in the validator probe.
- [ ] Run `ruby Scripts/validate-network-ci-config.rb`.

### Task 4: Android CI Validator False-Green Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] Add a failing workflow probe with a run step inserted between network validation and the final Gradle test step.
- [ ] Require validation, final wrapper validation, and the single real Gradle gate to be consecutive.
- [ ] Add failing dependency-verification tests for heredoc-hidden Gradle invocation and split `GITHUB_ENV`/`BASH_ENV` poisoning.
- [ ] Reject hidden Gradle invocations and dangerous env sink construction.
- [ ] Include root `gradle.properties` in dirty-tree guarded paths.
- [ ] Run Android validator tests.

### Task 5: Test-Trust and Runtime P2 Cleanup

**Files:**
- Modify as needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify as needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify as needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify as needed: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`

- [ ] Prove Android app-networking JUnit results are from the current run and contain required suites/methods.
- [ ] Tighten app-networking critical coverage so nested critical classes are not masked by broad wildcard presence checks.
- [ ] Fix Android empty fallback token and cancellation wrapping if still present after current code inspection.
- [ ] Require concrete `RealBackendConfigurationTests` methods in iOS unit guard.
- [ ] Run focused tests for each touched area.

### Task 6: Final Verification and Review

**Files:**
- No new production files expected.

- [ ] Run targeted iOS app/package tests touched by Tasks 1-5.
- [ ] Run targeted Android Gradle tests touched by Tasks 1-5.
- [ ] Run iOS and Android validators; if dirty-tree gates fail only because of current uncommitted work, record that separately.
- [ ] Run `git diff --check` in both repositories.
- [ ] Dispatch final review agents for runtime auth, CI validator trust, and parity/test trust.
- [ ] Fix confirmed review findings.

## Self-Review

- Spec coverage: Tasks 1-6 cover all current P1 findings and the highest-value P2 follow-ups from the latest review.
- Placeholder scan: no TODO/TBD placeholders remain.
- Type consistency: Android generation-returning clear mirrors the existing iOS method name and semantics; CI tasks stay inside existing validators.
