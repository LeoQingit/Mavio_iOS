# Network Review P1 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the confirmed P1/High runtime and governance findings from the latest multi-agent network review.

**Architecture:** Keep public API churn minimal. Close semantics should fail closed at auth entry points and preserve commit-started refresh work. Governance fixes should make local tests visible to CI rather than adding new runtime behavior.

**Tech Stack:** Swift Package tests/XCTest, Kotlin/JUnit, Gradle/Jacoco, shell/Ruby CI scripts.

---

### Task 1: iOS Refresh Close Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [x] Add a failing test where refresh has begun commit, `close(scope:)` runs, and the refresh still completes instead of being cancelled.
- [x] Add a failing test for close-before-commit still cancelling waiters.
- [x] Update `TokenRefreshFlight.cancelAll()` so commit-started flights are not cancelled.
- [x] Add closed-state checks to coordinated auth access entry points if current behavior allows token access after close.
- [x] Run focused Swift tests for token refresh coordinator and auth session close behavior.

### Task 2: Android AppAuth Close Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [x] Add failing tests for close then `ReuseIfValid`, close then `currentAccessTokenContext`, and close then direct current token helper.
- [x] Add a single fail-closed helper used by all access entry points.
- [x] Run focused Android app-networking tests.

### Task 3: CI Governance Visibility

**Files:**
- Inspect all changed files under the iOS root, iOS network package, Android root, and Android network package.
- Modify cross-repo pin files only after commits exist.

- [x] Ensure fixture/test additions are tracked in their owning repositories.
- [x] Add or update a local final-verification guard that fails on untracked network fixture/test files.
- [ ] Refresh cross-repo refs after the final committed SHAs exist.

### Task 4: Debug/Real-Backend Cleartext Defaults

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppNetworkEnvironmentProvider.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkEnvironmentProvider.kt`
- Modify Android real-backend support only if it has the same default.

- [x] Add tests or script validators proving default real-backend/debug base URLs are HTTPS or require explicit cleartext opt-in.
- [x] Keep local/developer override support explicit and documented.
- [x] Run CI config validators and affected networking tests.

### Task 5: Test Fidelity Follow-Ups

**Files:**
- Modify auth-401 fixture test fakes on both platforms.
- Modify Android upload-progress fixture driver and pipeline as needed.

- [x] Make auth failure gate tests observe real pipeline gate propagation.
- [x] Remove Android fake transport pre-clamp and move terminal-1.0 suppression into pipeline behavior if needed.
- [x] Run shared fixture tests on both platforms.

### Task 6: Final Verification

- [x] iOS: run focused Swift package tests for touched runtime and fixtures.
- [x] iOS: run `ruby Scripts/validate-network-ci-config.rb`.
- [x] Android: run focused app-networking tests.
- [x] Android: run `:mavio-network:check`.
- [x] Report any remaining external GitHub ruleset/HITL gates as external configuration, not code-complete claims.

---

### Task 7: Latest Review P1 Runtime Closure

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`

- [x] Add a failing iOS app test matching Android's overlapping refresh-failure clear behavior: a second bound session generation must be cleared when it arrives while the first clear is pending.
- [x] Change iOS app pending refresh-failure clear state from a single clear generation to a set of generations.
- [x] Replace the iOS app test that expects plain close to abandon an entered commit with the Android parity expectation: entered commit must finish and close owned resources afterward.
- [x] Add active commit accounting to iOS `AppAuthSessionCoordinator.close()`.
- [x] Add failing framework auth tests where `close()` races after awaited token callbacks and must reject token return.
- [x] Add post-await `closeState.ensureOpen()` checks before returning current/reused tokens.

### Task 8: Latest Review P1 CI Validator Closure

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`

- [x] Reproduce and lock down the iOS `run: true` bypass so required unit/coverage steps must invoke their actual scripts/commands.
- [x] Reproduce and lock down the Android inline-comment bypass so task names inside shell comments do not satisfy dependency-verification requirements.
- [x] Parse executable shell lines after stripping inline comments and fail on masked/no-op Gradle invocations.
- [x] Run both validators against current workflows and the two mutated negative cases.

### Task 9: Latest Review P1-Risk Follow-Up Split

**Files:**
- Modify issue docs under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [x] Track Android critical JaCoCo per-class/per-file branch threshold follow-up.
- [x] Track Android app direct HTTP audit widening follow-up.
- [x] Track iOS critical app networking/request per-file coverage follow-up.
