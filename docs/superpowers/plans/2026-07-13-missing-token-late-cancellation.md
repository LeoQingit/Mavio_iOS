# Missing-Token Late Cancellation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make native caller cancellation win after admitted missing-token cleanup on iOS and Android without rolling back login-required state.

**Architecture:** Give every public network request a short-lived authoritative-failure arbiter. Epoch retirement may cancel inner work, but the uncancelled outer caller can still receive the specific missing-token failure published after admitted cleanup; direct coordinator calls continue to use native cancellation checks.

**Tech Stack:** Swift concurrency/XCTest; Kotlin coroutines/kotlin.test.

## Global Constraints

- Admitted missing-token cleanup completes login-required state and generation-bound coordinator bookkeeping.
- Pre-admission cancellation remains state-neutral.
- Internal cleanup cancellation with an active caller remains diagnostic context on `invalidRequest`.
- Preserve fatal identity, close behavior, newer-login protection, retry policy, and public API.
- Never retain a caller `Task`/`Job`, match cancellation text/stack traces, or allow arbitrary `invalidRequest` values to bypass epoch fencing.
- Every public request, including nested requests, owns a fresh arbiter.
- Strict RED-GREEN TDD; do not stage or commit.

---

### Task 1: iOS request-level authoritative failure

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/RequestEpochFencing.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`

**Interfaces:**
- Consumes: `currentAccessTokenContext()`, `beforeRefreshFailureClearForTesting`, `UserCore.currentTokenSnapshot()`.
- Produces: unchanged public API with outer caller cancellation precedence and explicit missing-token authoritative failure delivery.

- [x] Add a gate-based test that pauses admitted missing-token cleanup, cancels the request, releases cleanup, and expects `CancellationError` plus `loginRequired == true`.
- [x] Run the focused test and confirm it fails with `NetworkError.invalidRequest`.
- [x] Add the smallest post-cleanup `Task.checkCancellation()` checkpoint.
- [x] Run the focused missing-token/close/newer-login tests and confirm they pass.
- [x] Add a real client test proving an uncancelled missing-token request returns `invalidRequest`, not self-retirement cancellation.
- [x] Add a cancellation gate immediately before transition admission and prove cancellation there remains state-neutral.
- [x] Add a request-scoped authoritative-failure arbiter and outer-result arbitration without retaining `Task`.
- [x] Add core tests for outer cancellation precedence and nested request isolation.
- [x] Cover the real `.refreshable` client path so nested refresh loading cannot strand the authoritative failure in an inner arbiter.
- [x] Consume a published failure only for inner cancellation; never override success, ordinary failure, or fatal identity.
- [x] Make missing-token transition-lock waiting cancellable before admission.
- [x] Move pending-clear participation/generation/staged-session mutation after admission and add a deterministic cancellation test for that branch.
- [x] Derive publication from the pending clear's aggregate completion result; a newer-generation no-op must not publish.
- [x] Require an actually retired lease before consuming a failure; nested same-epoch retirement propagates the specific failure to its parent arbiter, while no-provider cancellation never consumes it.
- [x] Prove pre-admission cancellation returns promptly without releasing blocked snapshot hooks.

### Task 2: Android request-level authoritative failure

**Files:**
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/RequestEpoch.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Test: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Test: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`

**Interfaces:**
- Consumes: `currentAccessTokenContext()`, `runRefreshFailureCleanup`, generation-bound `UserSessionStore` cleanup.
- Produces: unchanged public API with outer caller cancellation precedence and explicit missing-token authoritative failure delivery.

- [x] Add a deterministic test that blocks admitted cleanup, cancels the request, releases cleanup, and expects `CancellationException` plus completed login-required state.
- [x] Run the focused test and confirm it fails with `NetworkError.InvalidRequest`.
- [x] In the cleanup catch path, re-check the current coroutine context before suppressing a cleanup failure.
- [x] Run focused missing-token, cleanup-cancellation, fatal, close, and newer-login tests and confirm they pass.
- [x] Remove the `NetworkRequestCaller` strong-`Job` marker and its helper.
- [x] Change the real protected no-token client test from cancellation to `InvalidRequest` and confirm RED.
- [x] Add a request-scoped authoritative-failure arbiter and isolate inner epoch cancellation from the outer caller.
- [x] Add core tests for caller cancellation, self-retirement, nested request isolation, and no stale caller identity.
- [x] Add the late-cancellation regression to the required app test gate.
- [x] Publish only when generation-bound cleanup actually completed; close/newer-login early exits must not publish.
- [x] Install a fresh arbiter even when the auth session is not a lease provider.
- [x] Consume a published failure only for inner cancellation, and add all central arbitration/pre-admission tests to fail-closed required-test gates.
- [x] Derive publication from the pending clear's aggregate completion result; a newer-generation no-op must not publish.
- [x] Add the post-snapshot cancellation linearization check for pending-clear joins.
- [x] Require an actually retired lease before consuming a failure; nested same-epoch retirement propagates the specific failure to its parent arbiter, while no-provider cancellation never consumes it.

### Task 3: Review and verification

- [x] Fresh reviewers independently check iOS and Android against the approved design.
- [x] Run the iOS app test target containing `NetworkWiringTests`.
- [x] Run Android `:mavio-app-networking:test :mavio-app-networking:check --rerun-tasks`.
- [x] Run `git diff --check` in both roots and update the issue/SDD ledger with exact evidence.

## Completion Evidence

- iOS `swift test`: `640/640` passed; Simulator `NetworkWiringTests`: `181/181` passed.
- Android network and app-networking `test`/`check`: passed with required-test and coverage gates.
- Independent stable-state reviewers found no remaining P0/P1 in the completed implementations; all evidenced P2 follow-ups were closed.
