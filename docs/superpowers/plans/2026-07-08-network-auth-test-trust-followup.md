# Network Auth and Test Trust Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest source-controlled auth runtime and test-trust findings while keeping deferred URL and Gemini hard-cap decisions out of scope.

**Architecture:** Use existing app-auth/session abstractions. Add narrow internal operations where needed; do not add public framework API. Prefer behavior tests and structured result parsing over source/log substring proofs.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/coroutines, Bash/Ruby, xcodebuild `.xcresult`, Gradle.

---

## File Map

- `Mavio/Domain/UserCore.swift`: add generation-checked clear-and-require-login operation.
- `Mavio/Networking/AppAuthSessionCoordinator.swift`: use atomic clear-and-require-login for terminal refresh failures.
- `MavioTests/NetworkWiringTests.swift` or existing app-auth tests: prove overlapping invalidation cannot clear a newer session without login-required.
- `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`: release cancelled waiters after commit begins without cancelling commit.
- `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`: prove commit-phase waiter cancellation resumes.
- `Scripts/run-real-backend-tests.sh`: write and validate `.xcresult` structured test results.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`: add atomic clear-and-require-login operation.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`: use atomic operation and preserve terminal 401 primary error.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`: prove atomic login-required clearing and error preservation.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`: close unclaimed responses on setup failure.
- `/Users/leoqin/Developer/Mavio/mavio-network/.../OkHttpNetworkTransport` tests, or closest transport test file: prove unclaimed response closure.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`: enforce sibling iOS `HEAD == ios-ref.txt`.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh` if present, otherwise existing validator self-test script: add mismatch coverage.

### Task 1: iOS Atomic Terminal Invalidation

- [ ] Write a failing test that stages a terminal refresh-failure clear, changes the session generation before login-required marking, and verifies the final state is `token == nil` and `loginRequired == true`.
- [ ] Run the targeted XCTest and confirm it fails.
- [ ] Add `clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration` to `UserCore`.
- [ ] Update `AppAuthSessionCoordinator` terminal clear path to call the atomic operation.
- [ ] Run the targeted XCTest and existing login-required wiring tests.

### Task 2: iOS Commit-Phase Waiter Cancellation

- [ ] Write a failing `TokenRefreshCoordinator` test where two waiters share a refresh, commit is blocked, one waiter cancels, and the cancelled waiter resumes with `CancellationError` while commit continues for the other waiter.
- [ ] Run the targeted Swift package test and confirm it fails.
- [ ] Change `cancelWaiter` so `didBeginCommit` prevents task cancellation but does not prevent removing/resuming the cancelled waiter.
- [ ] Run targeted `TokenRefreshCoordinatorTests`.

### Task 3: iOS Real-Backend Structured XCTest Proof

- [ ] Extract real-backend XCTest proof into a helper that validates structured result data for the exact lifecycle test identifier and `Passed` status.
- [ ] Add fixture/probe coverage for passed, missing, failed, skipped, and forged-log cases.
- [ ] Add `-resultBundlePath` to the `xcodebuild test` invocation and validate the bundle through the helper.
- [ ] Run the helper tests or script probes locally without hitting the real backend.

### Task 4: Android Atomic Terminal Invalidation and Error Preservation

- [ ] Write a failing app-networking test proving terminal refresh failure clears and requires login atomically.
- [ ] Write a failing test proving terminal 401 still surfaces `Unauthorized` when cleanup/invalidation throws.
- [ ] Add `clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration` to `UserSessionStore`/`UserCore`.
- [ ] Update `AppAuthSessionCoordinator` to use the atomic operation and preserve the original request error.
- [ ] Run targeted app-networking tests.

### Task 5: Android OkHttp Response Ownership

- [ ] Write a failing transport test that forces response collection setup to throw before collector ownership is claimed and asserts the response is closed.
- [ ] Add response ownership cleanup in `OkHttpNetworkTransport.onResponse` catch path.
- [ ] Run targeted transport tests.

### Task 6: Android Validator Sibling HEAD Pin

- [ ] Add a failing validator test where `.github/network-ci/ios-ref.txt` resolves in sibling iOS repo but sibling `HEAD` differs.
- [ ] Update `validate-network-ci-config.sh` to fail closed on mismatch and warn/skip only when sibling checkout is missing.
- [ ] Run Android network CI validator tests.

### Task 7: Final Verification and Review

- [ ] Run targeted iOS app tests, Swift package tests, Android app-networking tests, Android transport tests, and validator tests.
- [ ] Run `git diff --check` in iOS root, Android root, and Android network submodule.
- [ ] Dispatch final review agents for iOS auth, Android auth/transport, and CI/test trust.
- [ ] Record any remaining GitHub settings or Gemini hard-cap decisions as deferred issues, not code TODOs.

## Self-Review

- The plan excludes URL/host/path/baseURL/upload-port defense work.
- The plan excludes Gemini memory-backed hard cap by explicit user decision.
- The plan separates source-controlled fixes from GitHub repository settings.
- Each task has a test-first step and a targeted verification command requirement.
