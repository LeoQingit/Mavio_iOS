# Network Post Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable findings from the latest multi-agent review without expanding deferred URL input-defense or public API scope.

**Architecture:** Keep changes inside existing CI validators, network runtime internals, and contract tests. Use existing public interfaces and behavior tests; avoid broad refactors.

**Tech Stack:** Ruby CI validation scripts, Swift/XCTest package tests, Kotlin/JUnit coroutine tests, Gradle/Jacoco, OkHttp MockWebServer.

---

### Task 1: iOS Android Pin Resolve Validation

**Files:**
- Modify: `.github/network-ci/android-ref.txt`
- Modify: `Scripts/validate-network-ci-config.rb`

- [x] **Step 1: Add a resolve assertion to the validator**

Add a helper that reads a pin file, locates the sibling Android repository at `../mavio_android`, and runs `git -C <repo> cat-file -e <sha>^{commit}` when that checkout exists. Missing sibling checkout prints a warning and does not fail.

- [x] **Step 2: Run validator with the current bad pin**

Run: `ruby Scripts/validate-network-ci-config.rb`

Expected: failure explaining that `.github/network-ci/android-ref.txt` does not resolve in the sibling Android checkout.

- [x] **Step 3: Update the pin**

Set `.github/network-ci/android-ref.txt` to `ca8af5fc6a6e31af81dcbb5f40a07eeaa878cafc`.

- [x] **Step 4: Run validator again**

Run: `ruby Scripts/validate-network-ci-config.rb`

Expected: `network CI configuration ok`.

### Task 2: Android Proactive Refresh Terminal 401

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [x] **Step 1: Add failing behavior test**

Add a test where proactive refresh returns `AuthSessionReuseRefreshFailure` with a fallback token and a `NetworkError.RequestFailed`, the protected endpoint returns 401, and the client throws the terminal `NetworkError.Unauthorized` while reporting auth cleanup once.

- [x] **Step 2: Run only the new test**

Run: `./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.<new test name>'`

Expected before implementation: failure showing the refresh request failure is thrown or cleanup is skipped.

- [x] **Step 3: Change unauthorized decision handling**

When a fallback-token request reaches a terminal 401 after a proactive network refresh failure, do not throw the proactive network error. Report refresh failure through the existing gate and return `TerminalUnauthorized`.

- [x] **Step 4: Re-run targeted tests**

Run: `./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest'`.

Expected: all pipeline tests pass.

### Task 3: Android Token Refresh Waiter Cancellation Window

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`

- [x] **Step 1: Add cancellation-window regression test**

Use `beforeAwaitingActiveFlight` or a minimal test hook so a joined waiter is cancelled after registration but before it reaches `result.await()`. Assert active waiter count drops to zero and commit is prevented.

- [x] **Step 2: Run only the new test**

Run: `./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.<new test name>'`

Expected before implementation: failure due retained waiter or unexpected commit.

- [x] **Step 3: Make waiter registration cancellation-safe**

Move waiter observation/unregistration into a structure that unregisters in a non-cancellable cleanup when cancellation happens before or during await. Keep commit-drain behavior for already-begun commits.

- [x] **Step 4: Re-run coordinator tests**

Run: `./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'`.

Expected: all coordinator tests pass.

### Task 4: iOS Redirect Fixture Body Coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RedirectPolicyContractFixtureTests.swift`

- [x] **Step 1: Add body-emission tracking to the fixture**

Track redirect body bytes sent by blocked redirect routes.

- [x] **Step 2: Assert blocked redirects send but do not retain body**

For cases expecting 302, assert the fixture route emitted a non-empty redirect body and the returned body remains the fixture expected empty string.

- [x] **Step 3: Run targeted Swift test**

Run: `swift test --package-path Packages/MavioNetwork --filter RedirectPolicyContractFixtureTests`

Expected: pass without timing sleeps.

### Task 5: Test Quality Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt`

- [x] **Step 1: Remove timing from redirect body test**

Replace the throttled 4 KiB redirect body and `withTimeout(1_000)` assertion with a deterministic same-origin redirect behavior check that verifies redirect body is not surfaced.

- [x] **Step 2: Replace source-order tests with behavior checks**

Keep cleanup and stale-commit semantics covered through public test helpers or direct coordinator/client behavior. If a source audit remains necessary, make it assert the presence of a contract marker rather than exact statement ordering.

- [x] **Step 3: Improve Gradle coverage gate test**

Check actual Gradle task graph or task availability for Jacoco coverage verification instead of relying only on raw build script strings.

- [x] **Step 4: Run affected Android tests**

Run: `./gradlew :mavio-network:test :mavio-app-networking:test`.

Expected: all affected tests pass.

### Task 6: Final Verification And Review

**Files:**
- Update reverse CI pins if repository HEADs changed.
- Update issue files with completion notes.

- [x] **Step 1: Run targeted iOS and Android gates**

Run module-level tests for changed package/module areas and both CI config validators.

- [x] **Step 2: Dispatch read-only subagent reviews**

Use independent agents for CI/pin, Android runtime concurrency, iOS parity fixture, and test-quality review.

- [x] **Step 3: Commit by repository**

Commit each repo with scoped messages and keep worktrees clean.
