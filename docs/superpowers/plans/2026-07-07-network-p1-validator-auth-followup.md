# Network P1 Validator/Auth Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest P1 validator/auth findings across iOS and Android without public API expansion.

**Architecture:** Keep changes inside existing validators, auth sessions, and production factory wiring. Use strict allow-list validation for shell gates, close-aware commit authorization for Android auth parity, and the existing `UserCore.setLoginVC()` seam for production invalidation.

**Tech Stack:** Bash, Ruby, Swift/SwiftPM, Kotlin/JUnit/Gradle.

---

### Task 1: CI Validator False-Green Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Add failing validator probes for Android conditional/custom-shell/env/function/trap/background bypasses.
- [ ] Restrict Android accepted Gradle gate steps to one direct `./gradlew` command and no custom execution surface.
- [ ] Add failing iOS probes for critical path spoof, second Gradle segment, and modified tracked dirty tree.
- [ ] Make iOS path matching boundary-aware, reject Gradle separators, and validate tracked/submodule dirty status.
- [ ] Run Android validator tests and iOS network CI config validator.

### Task 2: Android Auth Close Commit Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] Add failing tests proving null-refresh commits after close are rejected and matching non-nil commits can finish through close.
- [ ] Gate `AuthSession.commitRefreshedSession` on closed state and `TokenRefreshCommitAuthorization.current()`.
- [ ] Run focused token refresh coordinator tests.

### Task 3: Production Auth Invalidation Wiring

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/Networking/NetworkClientTests.swift` or nearest existing source-shape test
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] Add failing guards proving production factories do not use the no-op invalidation default.
- [ ] Wire iOS shared coordinator invalidation to `UserCore.shared.setLoginVC()`.
- [ ] Wire Android shared coordinator invalidation to `UserCore.shared.setLoginVC()`.
- [ ] Run focused app-networking/client tests.

### Task 4: Final Review

**Files:**
- All modified files above.

- [ ] Run formatting/diff checks and focused tests.
- [ ] Dispatch subagent review for validator security, auth concurrency parity, and production wiring.
- [ ] Fix any confirmed issues from review.
