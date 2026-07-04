# Network Runtime Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest multi-agent review findings without expanding public API or touching deferred URL/host/path/baseURL defenses.

**Architecture:** Keep fixes in the existing runtime and script boundaries. Android transport fixes stay in `OkHttpNetworkTransport`/`ResponseBodyCollector` tests; iOS progress fixes stay in `NetworkProgressRelay`; CI hardening stays in workflow validators and runner scripts.

**Tech Stack:** Swift Package/XCTest, Kotlin/JUnit/kotlinx-coroutines-test, OkHttp MockWebServer, GitHub Actions YAML, Ruby/Bash validators.

---

### Task 1: Android transport timeout and fatal-error correctness

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] Add a failing test proving a call-canceled `IOException` during response collection is returned as `NetworkError.RequestFailed`, not `CancellationException`, unless coroutine cancellation/transport close requested it.
- [ ] Add a failing test proving fatal `Error` is not swallowed after the continuation has already been completed.
- [ ] Replace response-body collection cancellation probing with an explicit cancellation/close flag rather than `call.isCanceled()`.
- [ ] Re-throw fatal `Error` after cleanup when it races with an already-completed continuation.
- [ ] Run targeted Android transport tests.

### Task 2: iOS queued terminal upload progress ordering

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] Add a failing test where an intermediate progress callback is queued behind a terminal callback on a concurrent queue and must not emit after `1.0`.
- [ ] Mark the relay terminal before enqueueing terminal progress, and drop later/interleaved intermediate progress.
- [ ] Preserve cancellation behavior and release of retained progress handlers.
- [ ] Run the targeted iOS upload progress tests.

### Task 3: CI checkout and pinned Android ref signal

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Ensure tracked: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh`

- [ ] Ensure iOS repo checkouts fetch submodules recursively for jobs that run Swift package tests.
- [ ] Extend the Ruby validator to require recursive iOS checkout where needed.
- [ ] Keep Android checkout pinned by `MAVIO_ANDROID_REF`, and document that the ref must be advanced after Android changes are pushed.
- [ ] Run `bash -n` and Ruby CI validator.

### Task 4: Retry budget and backend diagnostic summary

**Files:**
- Modify Android and iOS endpoint pipeline/error classifier files only if tests prove current behavior is wrong.
- Test the smallest public behavior around upload retry budgets and oversized backend diagnostic summaries.

- [ ] Add or update tests for upload retry budget semantics.
- [ ] Add or update tests for backend summary extraction when large diagnostic fields precede `msg`.
- [ ] Implement the minimal parser/budget adjustment needed by failing tests.
- [ ] Run targeted parity tests.

### Task 5: Real-backend cleanup, secret handling, and no-op signal

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify docs only where they currently encourage inline secrets or stale prerequisites.

- [ ] Make cleanup timeouts bounded and tied to the configured cleanup grace where practical.
- [ ] Avoid encouraging inline verification-code commands in docs.
- [ ] Add validator or source-shape tests for fail-closed skip behavior where existing shell tests are unavailable.
- [ ] Run script syntax and validator checks.

### Task 6: Fixture/test coverage and docs drift cleanup

**Files:**
- Modify fixture tests and contract docs only for verified drift.

- [ ] Fail unknown fixture destinations instead of skipping in iOS shared fixture tests.
- [ ] Remove Android header fixture metadata spoofing if a real Android metadata expectation is now available; otherwise document the fixture as canonical header-policy input.
- [ ] Correct upload progress docs to say terminal progress is emitted after successful decode.
- [ ] Run fixture tests or loaders on both platforms where feasible.
