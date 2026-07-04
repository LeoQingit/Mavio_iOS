# Network Review Remediation Wave Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the latest multi-agent network review findings without changing URL/host/path/baseURL input-defense policy.

**Architecture:** Treat runtime cancellation/cleanup correctness as the first release blocker, then harden CI gates so regressions fail closed. Public API surface changes are isolated because they can create source/binary compatibility breaks.

**Tech Stack:** Kotlin/JVM, OkHttp, coroutines, SwiftPM/Xcode shell CI, GitHub Actions.

---

### Phase 1: Android Runtime Cancellation And Fatal Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] Write failing tests proving upload progress cancellation survives the real OkHttp callback path as `CancellationException`.
- [ ] Implement a cancellation-carrying `IOException` or equivalent wrapper and unwrap it in transport/error cancellation classification.
- [ ] Write failing tests proving fatal `Error` becomes the primary close failure in app glue.
- [ ] Reuse or mirror core close-failure aggregation semantics.
- [ ] Run focused Gradle tests with JDK 17.

### Phase 2: Real Backend Cleanup And Release Gate Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendAccountTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Test/validate through existing validator.

- [ ] Write failing test proving cancellation after verified identity still runs cleanup before rethrow.
- [ ] Move Android real-backend failure cleanup into a shared cleanup path for non-fatal cancellation and non-cancellation failures.
- [ ] Change real-backend workflow default so device phases run by default for release-gate semantics.
- [ ] Extend iOS CI validator so future workflow edits cannot silently restore default device skip.

### Phase 3: CI Coverage And Supply Chain Hygiene

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.gitmodules`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`

- [ ] Add a fail-closed SwiftPM package coverage gate or explicit validator guard for package threshold enforcement.
- [ ] Run Android validator negative tests in CI.
- [ ] Remove mutable `branch = main` submodule hint.
- [ ] Update Android-to-iOS pin to the current iOS companion commit after iOS-side changes land.
- [ ] Clear ignored Xcode `xcuserdata` local artifacts.

### Phase 4: Public API Surface Decisions

**Files:** TBD after human decision.

- [ ] Decide whether to break/source-hide Android auth coordinator public protocol types now or mark them explicit supported integration API.
- [ ] Decide whether iOS `TokenRefreshCoordinator` should become internal/SPI-only in this release.
- [ ] Decide whether Android `RetainedResponseBody.data` should be removed, deprecated, or kept as explicit public API.
