# Network Red-Team Follow-Up Batch 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest P1/P2 red-team findings in auth lifecycle, CI trust, parity fixtures, and coverage gates.

**Architecture:** Use existing generation gates, TaskLocal refresh-failure context, workflow validators, and contract fixtures. Keep changes narrow and test-first; do not add public API unless existing internal SPI cannot carry the required context.

**Tech Stack:** Swift/XCTest/SwiftPM/xcodebuild, Kotlin/JUnit/Gradle, Bash/Ruby GitHub Actions validators.

---

### Task 1: Android CI Trust Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [ ] Add failing validator tests for repo-controlled scripts writing `GITHUB_ENV`/`BASH_ENV` before Gradle.
- [ ] Add failing validator tests for unquoted `$MAVIO_NETWORK_CONTRACT_FIXTURES` Gradle argument injection.
- [ ] Require clean shell execution for final Gradle gate and wrapper-before-tests gate.
- [ ] Require `MAVIO_IOS_LOCAL_REPO: ${{ github.workspace }}/mavio_ios` on both validator and validator-test steps.
- [ ] Run `bash Scripts/validate-gradle-dependency-verification-tests.sh`.
- [ ] Run `MAVIO_IOS_LOCAL_REPO=/tmp/missing bash Scripts/validate-network-ci-config.sh` and expect dirty-tree guard after static checks.

### Task 2: iOS Refresh-Client Failure Generation Safety

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] Add failing test where refresh-client terminal failure is delayed, user generation advances, and old failure must not clear the newer token.
- [ ] In `CurrentTokenAuthSession.handleRefreshFailure()`, forward `TokenRefreshFailureReportGate.current` to `AppAuthSessionCoordinator.handleRefreshFailure(failureReportGate:)`.
- [ ] Run targeted `xcodebuild` test.

### Task 3: Android Auth Parity and Cleanup Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] Add Android generation-bound invalidation test matching iOS semantics.
- [ ] Add `sessionRequiresLoginIfSessionGeneration` to Android `UserSessionStore`/`UserCore`.
- [ ] Use that method before emitting Android session invalidation.
- [ ] Add cleanup cancellation/fatal tests for replayed 401 and terminal refresh failure cleanup.
- [ ] Preserve `CancellationException`; rethrow JVM fatal errors instead of suppressing.
- [ ] Add wrapped fatal cause tests for refresh load/commit.
- [ ] Run targeted Gradle tests with `--rerun-tasks`.

### Task 4: iOS Commit Authorization Cancellation Window

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`

- [ ] Add failing test where authorization callback blocks, close happens, callback resumes, and commit must not run.
- [ ] Move the non-cancellable commit point until after authorization succeeds and close/cancel is rechecked.
- [ ] Ensure authorized state is unwound with `endAuthorizedRefreshCommit`.
- [ ] Update stale comments about cancelled waiters.
- [ ] Run `swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests` and coordinated auth tests.

### Task 5: Fixture, Coverage, Workflow, and Pin Polish

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/Auth401ReplayContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/Auth401ReplayContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`

- [ ] Add fixture tests for real `AuthSessionReuseRefreshFailure` / wrapped refresh failure shape.
- [ ] Make SwiftPM package coverage compute only `Sources/MavioNetwork`.
- [ ] Add `Mavio/Domain/UserCore.swift` and `Mavio/App/ContentView.swift` to critical coverage patterns.
- [ ] Move iOS real-backend network CI validator before mutable repo scripts/provisioning.
- [ ] Advance Android iOS pin to the paired iOS HEAD when finalizing.
- [ ] Run validators and targeted fixture tests.

### Task 6: Final Review

- [ ] Run `git diff --check` in iOS root, iOS package, Android root, Android network module.
- [ ] Run targeted iOS and Android tests.
- [ ] Dispatch subagent review over changed files.
- [ ] Triage reviewer findings before final response.
