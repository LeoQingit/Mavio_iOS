# Auth Invalidation State-Only Contract Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: use Subagent-Driven Development and TDD. Complete one RED-GREEN slice at a time and obtain fresh specification and code-quality review before integration.

**Goal:** Eliminate stale post-validation auth invalidation callbacks and use authoritative login-required state as the only dual-platform app contract.

**Architecture:** Keep terminal session cleanup at the existing generation-checked `UserCore` write boundary. Delete the detached callback channel instead of adding another validation window, holding locks across external code, or introducing authority-token callbacks.

**Tech Stack:** Swift concurrency/XCTest, Kotlin coroutines/StateFlow/JUnit, Gradle

---

## Task 1: iOS State-Only Invalidation

**Files:**
- Modify `Mavio/Networking/AppAuthSessionCoordinator.swift`.
- Modify `MavioTests/NetworkWiringTests.swift`.

- [ ] Add or strengthen a public-behavior test proving terminal refresh failure publishes login-required state and a replacement login publishes `false` without callback assistance.
- [ ] Add a source-shape assertion that production `AppAuthSessionCoordinator` contains no `sessionInvalidationHandler`, `notifySessionInvalidationIfCurrent`, or callback-only pre-handler hook.
- [ ] Run the focused test and prove RED against the current callback-bearing source/API.
- [ ] Remove the callback field and initializer argument, callback-only hook, detached notification method, and callback invocation branches.
- [ ] Remove or rewrite callback timing/count/error/cancellation tests so they assert authoritative state, generation, cancellation, and cleanup behavior instead.
- [ ] Run focused `NetworkWiringTests`, then the complete iOS test suite.
- [ ] Commit the iOS slice in the root repository.

## Task 2: Android State-Only Invalidation

**Files:**
- Modify `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`.
- Modify `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`.
- Modify `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`.
- Modify `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`.

- [ ] Add or strengthen a facade behavior test proving terminal failure publishes `loginRequiredState = true` and replacement login publishes `false` without callback assistance.
- [ ] Add an API/source-shape assertion rejecting `sessionInvalidationHandler` in coordinator and facade production sources while preserving Java-callable `configureShared(DeviceInfoProvider)`.
- [ ] Run the focused test and prove RED against the current callback-bearing API.
- [ ] Remove callback storage and invocation from the coordinator, including callback-only error/cancellation paths and hooks.
- [ ] Remove callback parameters from `Dependencies.production/static/placeholderForTesting`, `configureShared`, and coordinator factories. Keep the one-argument Java entry point.
- [ ] Remove or rewrite callback-only tests to assert state, generation, cleanup, cancellation, and close behavior.
- [ ] Run focused coordinator/facade tests, full app-networking tests, and Android core checks.
- [ ] Commit the Android app-networking slice and advance the Android parent gitlink if applicable.

## Task 3: Parity Verification And Closeout

**Files:**
- Modify `docs/superpowers/issues/2026-07-11-auth-invalidation-state-only-contract.md`.

- [ ] Verify repository searches find no production or test use of `sessionInvalidationHandler` on either platform.
- [ ] Run full dual-platform gates and existing auth/session epoch suites.
- [ ] Dispatch a fresh specification reviewer for every acceptance criterion.
- [ ] Dispatch a separate concurrency/API reviewer for stale effects, cancellation policy drift, public API residue, and test determinism.
- [ ] Fix any confirmed P1/P2 regression and rerun verification.
- [ ] Mark the issue complete with commits and test evidence. Do not push or modify GitHub configuration.
