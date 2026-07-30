# Network Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable July 6 network review findings without changing URL/host/path/baseURL input-defense behavior or human-owned API decisions.

**Architecture:** Keep each fix as a narrow vertical slice with a behavior test or validator first. Cross-repo parity-sensitive changes must update the producing repo first, then refresh pins/docs only after verification.

**Tech Stack:** SwiftPM/XCTest, Xcode XCTest, Kotlin/JVM, Gradle, OkHttp, Kotlin coroutines, GitHub Actions, Bash/Ruby validators.

---

## Task 1: Real-Backend AVD Gate

**Files:**
- Modify: `.github/workflows/network-real-backend.yml`
- Modify: `Scripts/validate-network-ci-config.rb`
- Test: `Scripts/validate-network-ci-config.rb`

- [ ] Add a failing validator assertion that `network-real-backend.yml` provisions the default Android AVD before `Scripts/run-cross-platform-network-tests.sh`.
- [ ] Run `ruby Scripts/validate-network-ci-config.rb` and confirm it fails.
- [ ] Add workflow steps that install required Android SDK components and create the default `MavioNetworkApiTest` AVD if missing.
- [ ] Run `ruby Scripts/validate-network-ci-config.rb` and confirm it passes.
- [ ] Commit `fix: provision android avd for real backend gate`.

## Task 2: Device Skip Fail-Closed Release Mode

**Files:**
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `.github/workflows/network-real-backend.yml`
- Modify: `Scripts/validate-network-ci-config.rb`
- Test: shell invocations of `Scripts/run-cross-platform-network-tests.sh`

- [ ] Add a failing script-level check that `MAVIO_RELEASE_GATE=1 MAVIO_SKIP_DEVICE_TESTS=1` exits non-zero before phase execution.
- [ ] Add `MAVIO_RELEASE_GATE: "1"` to the real-backend workflow.
- [ ] Add a validator assertion that the workflow sets release-gate mode and still does not set `MAVIO_SKIP_DEVICE_TESTS`.
- [ ] Run the all-skip and release-skip guard commands and confirm expected failures.
- [ ] Commit `fix: fail closed on release device skips`.

## Task 3: Android Stale Auth Failure Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] Add a failing test where `handleRefreshFailure()` starts, a newer token is committed, and the delayed clear must not remove it.
- [ ] Add `clearSessionIfSessionGeneration(expectedGeneration: Long): Boolean` to `UserSessionStore` and `UserCore`.
- [ ] Capture the observed generation before failure cleanup and clear only when generation still matches.
- [ ] Run focused `AppAuthSessionCoordinatorTest`.
- [ ] Commit `fix: ignore stale android auth failure cleanup`.

## Task 4: iOS Redirect Fixture Stability

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/RedirectPolicyContractFixtureTests.swift`

- [ ] Reproduce the current fixture flake with the redirect contract test.
- [ ] Remove asynchronous completion of the original redirect response after `wasRedirectedTo`.
- [ ] Run redirect contract tests repeatedly.
- [ ] Commit in `Packages/MavioNetwork` as `test: stabilize redirect contract fixture`.
- [ ] Update iOS root package pointer and commit.

## Task 5: Android Replay Upload Progress Monotonicity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add a failing test for replay-safe upload retry with progress values that would otherwise reset to `0.0`.
- [ ] Add a shared monotonic progress adapter around the per-attempt progress callback.
- [ ] Ensure terminal `1.0` is still emitted only after decode success.
- [ ] Run focused `NetworkPipelineTest`.
- [ ] Commit in `mavio-network` as `fix: keep upload retry progress monotonic`.
- [ ] Update Android root submodule pointer and commit.

## Task 6: Android Upload Snapshot I/O Dispatching

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add a failing test proving replay-safe file snapshot capture runs on an injected I/O dispatcher.
- [ ] Add an internal `snapshotDispatcher` dependency defaulting to `Dispatchers.IO`.
- [ ] Wrap blocking snapshot capture in `withContext(snapshotDispatcher)`.
- [ ] Run focused upload replay tests.
- [ ] Commit in `mavio-network` as `fix: dispatch upload replay snapshots to io`.
- [ ] Update Android root submodule pointer and commit.

## Task 7: Android Response Body Collection Dispatching

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] Add a failing test proving response body collection is dispatched off the OkHttp callback thread.
- [ ] Add an injected response-body dispatcher defaulting to `Dispatchers.IO`.
- [ ] Move `ResponseBodyCollector.collect` execution into that dispatcher while preserving close/cancel behavior.
- [ ] Run focused `OkHttpTransportTest`.
- [ ] Commit in `mavio-network` as `fix: dispatch okhttp body collection`.
- [ ] Update Android root submodule pointer and commit.

## Task 8: Source Audit Gate Hardening

**Files:**
- Modify only gates where behavior coverage can replace source-string checks.
- Candidate files: `Scripts/validate-network-ci-config.rb`, Android `GradleSmokeTest.kt`, iOS backend smoke cleanup tests.

- [ ] Audit each source-string check reported by review and classify it as CI-config validation, runtime behavior, or documentation guard.
- [ ] Replace runtime source-string checks with behavior tests where practical.
- [ ] Keep CI workflow/source validation only for workflow configuration invariants.
- [ ] Run affected tests and validators.
- [ ] Commit `test: harden network gate behavior checks`.

## Task 9: Final Verification and Multi-Agent Review

**Files:**
- Modify: docs/pin/tracker files only if new commits require pin refresh.

- [ ] Run iOS validators and focused SwiftPM/Xcode tests.
- [ ] Run Android validators and focused Gradle tests.
- [ ] Verify four worktrees/subrepos are clean.
- [ ] Refresh cross-repo pins for latest substantive counterpart commits.
- [ ] Dispatch read-only multi-agent final review.
- [ ] Close phase issues when accepted.
