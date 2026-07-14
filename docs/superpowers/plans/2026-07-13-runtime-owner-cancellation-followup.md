# Runtime Owner And Cancellation Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix five verified owner, cancellation, drain, and close-result races while preserving the current public API and accepted runtime semantics.

**Architecture:** Bind ambient Android capabilities to opaque owner identity, route registered waiter cancellation through one cleanup funnel, and move iOS cancellation/result arbitration to the existing lifecycle boundaries. Android tasks execute serially and iOS tasks execute serially, while the two platform pipelines run concurrently.

**Tech Stack:** Kotlin 2.x, kotlinx.coroutines, kotlin.test, Gradle; Swift 6, Swift concurrency, XCTest, SwiftPM/xcodebuild.

## Global Constraints

- Strict RED-GREEN TDD; capture the expected failing assertion before production edits.
- No stable app-facing API, dependency, retry, timeout, URL validation, logging, TLS, or upload-policy changes. The approved Android exception is one additive target-aware overload on the existing opt-in authorization type.
- Preserve fatal identity, cancellation identity, session epoch/generation fencing, terminal cleanup, and newer-login supersession.
- Do not stage, commit, clean, reset, or revert the existing dirty worktrees.
- Android and iOS may run concurrently; tasks touching the same platform run serially.

---

### Task 1: Android refresh commit target identity

**Files:**
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify if required by fail-closed registry: `mavio-network/build.gradle.kts`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

**Interfaces:**
- Consumes: `TokenRefreshCommitAuthorization.from(result, failureReportGate)` and `CoordinatedAuthSession.ensureOpenForCommit`.
- Produces: an authorization that requires `AuthSessionRefreshLoading` object identity, plus a source-compatible legacy overload that fails closed.

- [x] Add a test with sessions A and B: A's commit context invokes closed B with A's result and asserts `AuthSessionClosedBeforeRefreshCommit` plus zero B callback calls.
- [x] Run `./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.*foreign*authorization*' --rerun-tasks --no-daemon --max-workers=1` and confirm the foreign callback is incorrectly invoked.
- [x] Store the exact refresh target in `TokenRefreshCommitAuthorization` and require `authorizedTarget === target` in the target-aware `authorizes` overload.
- [x] Deprecate the legacy one-argument overload and make it fail closed because it cannot prove receiver identity.
- [x] Pass the active `authSession` when constructing authorization and `this` when a coordinated session validates it.
- [x] Migrate the production app auth adapter to the target-aware overload using the exact coordinated-session target for that commit.
- [x] Run the RED command unchanged and confirm it passes.
- [x] Run the existing authorized/unregistered close-commit tests and confirm same-session behavior remains green.
- [x] Run the app close-after-low-level-authorization regression and confirm the committed token is returned.

### Task 2: Android refresh waiter cancellation cleanup

**Files:**
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify if required by fail-closed registry: `mavio-network/build.gradle.kts`

**Interfaces:**
- Consumes: `registeredFlight`, `TokenRefreshFlight.value`, `unregisterWaiterNonCancellable`, and unobserved-fatal recording.
- Produces: exactly-once waiter cleanup after ownership enters `value`.

- [x] Add a deterministic test that holds the initial flight mutex, cancels a registered waiter blocked at `value`, releases the holder, and asserts the cancelled waiter count reaches zero.
- [x] Extend the test to cancel the final live waiter and assert the refresh callback never commits.
- [x] Add a separate fatal variant proving `closeAndDrain` observes the exact fatal after all real waiters cancel.
- [x] Run the focused test class and confirm at least the leaked-waiter assertion fails before production changes.
- [x] Move the initial `mutex.withLock` into `value`'s existing cancellation cleanup scope; retain outer cleanup only for pre-entry cancellation.
- [x] Run the focused tests unchanged and confirm all variants pass.
- [x] Run existing cancellation-before-await, cancellation-after-await, commit-started, and fatal-drain tests.

### Task 3: Android coordinator-owned drain context

**Files:**
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify if required by fail-closed registry: `mavio-network/build.gradle.kts`

**Interfaces:**
- Consumes: `CurrentFlightContext`, `closeAndDrain`, `cancelAndDrain`.
- Produces: an opaque coordinator identity installed in every current-flight context.

- [x] Add a test that blocks B's commit, starts B close, invokes `B.closeAndDrain()` from A's commit context, and proves the call remains suspended until B is released.
- [x] Add a failure variant proving B's drain failure reaches the foreign caller.
- [x] Run the focused tests and confirm B currently returns before its barrier.
- [x] Add a private coordinator identity token and include it in `CurrentFlightContext` construction.
- [x] Allow the early-return branch only when the ambient owner token is identical to the current coordinator's token.
- [x] Run the focused tests unchanged and existing same-coordinator reentrant tests; confirm foreign waits and self-reentrancy does not deadlock.
- [x] Run `./gradlew :mavio-network:test :mavio-network:check --rerun-tasks --no-daemon --max-workers=1`.

### Task 4: iOS pre-cancelled request admission

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`

**Interfaces:**
- Consumes: `NetworkRequestEpochStartLatch`, epoch child task, borrow cancellation, and caller cancellation handler.
- Produces: handler-before-latch ordering with cancellation-safe latch release.

- [x] Add an epoch-provider test that invokes a request from an already-cancelled task and records auth-operation and transport-operation counts.
- [x] Assert native `CancellationError`, zero auth/transport counts, and completed child/borrow cleanup.
- [x] Run `swift test --filter NetworkRequestEpochLeaseTests` and confirm the admission count is nonzero under a deterministic latch hook or ordering probe.
- [x] Install `withTaskCancellationHandler` before opening the latch; have `onCancel` cancel the child and open the latch.
- [x] Check caller cancellation before normal latch opening, while keeping the cancel path able to release the child.
- [x] Run the RED test unchanged and confirm zero admission.
- [x] Run epoch retirement, nested request, authoritative failure, committed-success, and fatal-identity focused tests.

### Task 5: iOS login commit close-result consistency

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

**Interfaces:**
- Consumes: `AppAuthSessionCommitAuthorization`, `AppAuthSessionCoordinatorLifecycle`, `pendingAuthSessionCommit`, and close cleanup.
- Produces: a close-specific pending-commit clear that preserves already-entered authorization.

- [x] Add a test using `afterAuthSessionCommitUserCoreUpdateForTesting` to pause after token write, close the coordinator, wait for close cleanup, then release the commit.
- [x] Assert RED: result is currently `false` while token is present and `loginRequired` is false.
- [x] Add a lifecycle query that reports whether the exact authorization entered its write boundary.
- [x] Split close cleanup from transition supersession: close preserves an entered pending commit; new login still revokes and clears it unconditionally.
- [x] Run the RED test unchanged and confirm result `true` agrees with token/generation/login-required state.
- [x] Run close-before-write and newer-login-after-write tests and confirm they still return `false` with their existing state assertions.
- [x] Run the complete `NetworkWiringTests` target.

### Task 6: Independent review and full verification

**Files:**
- Update: the five issue files in `docs/superpowers/issues/`
- Update: `.superpowers/sdd/progress.md`

**Interfaces:**
- Consumes: completed Android and iOS diffs and RED/GREEN evidence.
- Produces: reviewed implementation and exact completion evidence.

- [x] Dispatch independent specification and code-quality reviewers for the Android and iOS diffs.
- [x] Apply only evidenced corrections and rerun affected focused tests.
- [x] Run `swift test` in `Packages/MavioNetwork`.
- [x] Run the full iOS Simulator `NetworkWiringTests` target.
- [x] Run Android `:mavio-network:test :mavio-network:check --rerun-tasks --no-daemon --max-workers=1`.
- [x] Run Android app-networking tests if public integration or app wiring changed.
- [x] Run `git diff --check` in both roots and both network submodules and confirm no staged changes.
- [x] Mark each issue and SDD ledger entry complete with exact test counts/results.

Final evidence: four independent batch reviewers found no production P1/P2 defects. Four test-governance findings were reproduced and corrected: the iOS snapshot-window race passed 20/20 focused and 182/182 full-target tests; two Android reentrant-drain timing defects passed 20/20 and 30/30 focused stress plus three consecutive 74-test class runs; and the two new iOS regressions are present in synchronized fail-closed manifests. Fresh full verification passed iOS package 641/641, iOS Simulator 182/182, Android network 644 total with one optional skip and zero failures, Android required 41/41, Android app-networking 236/236, and app required 214/214.
