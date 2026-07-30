# Network P1/P2 Wrapped Fatal And CI Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest P1/P2 review findings for Android wrapped fatal handling and iOS-controlled Android Gradle CI trust.

**Architecture:** Reuse existing fatal classification and CI validator patterns. Keep fixes narrow: no public API changes, no URL/input-defense work, no Gemini memory hard cap.

**Tech Stack:** Kotlin/JUnit/coroutines, Swift/Bash/Ruby CI scripts, Gradle, GitHub Actions workflow guards.

---

### Task 1: Android Wrapped Fatal Runtime Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] Add failing tests for wrapped fatal in reactive force refresh, proactive auth, transport adapter, manual refresh, and discard cleanup.
- [ ] Run targeted tests and verify failures prove wrapped fatal is currently downgraded.
- [ ] Add `fatalErrorOrNull()` checks at the generic catch/discard boundaries.
- [ ] Run targeted tests and `:mavio-network:test`.

### Task 2: iOS-Controlled Android Gradle CI Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Add failing validator probes for missing runner-local wrapper verification and Android Gradle file mutation.
- [ ] Run validator and verify it fails for the new probes.
- [ ] Add runner-local wrapper verification immediately before each Android `./gradlew`.
- [ ] Extend validator to reject runner mutation of Android wrapper, dependency verification metadata, and lockfiles.
- [ ] Run validator and script syntax checks.

### Task 3: Review And Regression

**Files:**
- All touched files above.

- [ ] Dispatch subagent review for Android runtime fatal semantics.
- [ ] Dispatch subagent review for iOS CI hardening.
- [ ] Run Android `:mavio-network:test :mavio-app-networking:test :mavio-app-networking:requiredAppNetworkingTests`.
- [ ] Run iOS `swift test --package-path Packages/MavioNetwork`.
- [ ] Run Android dependency verification validators and fixture mirror.
- [ ] Run `git diff --check` in both repositories.
