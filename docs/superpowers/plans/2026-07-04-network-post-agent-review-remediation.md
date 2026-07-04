# Network Post-Agent Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve the actionable post-agent network review findings without touching deferred URL/host/path/baseURL defenses.

**Architecture:** Use narrow TDD slices. Runtime changes stay inside existing pipeline/collector abstractions. API-decision findings become explicit backlog issues instead of speculative public API churn.

**Tech Stack:** Swift Package Manager, XCTest/Swift Testing, Kotlin/JVM, Gradle, bash, Ruby CI validators.

---

### Task 1: Submission Boundary Audit

**Files:**
- Inspect: `/Users/leoqin/Developer/Mavio/mavio_ios`
- Inspect: `/Users/leoqin/Developer/Mavio/mavio_android`
- Inspect: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- [x] List newly required untracked files with `git status --short`.
- [x] Confirm the required files are either staged later or explicitly listed for the user.
- [x] Do not stage unrelated old issue/spec/plan files unless they belong to this remediation.

### Task 2: Android Plain Auth Proactive Failure Notification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] Add a failing test where a plain/custom auth session throws `NetworkError.Unauthorized` from `ReuseIfValid` before the request is sent and `onRefreshFailed` is called once.
- [x] Add a failing test where a plain/custom auth session throws a non-network exception from `ReuseIfValid` and `onRefreshFailed` is called once.
- [x] Add a cancellation/fatal guard if existing tests do not cover it.
- [x] Implement the minimal catch path in `refreshTokenBestEffortIfNeeded`.
- [x] Run focused tests, then `:mavio-network:check`.

### Task 3: iOS Raw Collector Backend Summary Scan

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`

- [x] Add a failing test for raw `bytes(for:)` collection where `code` appears before a large `detail` and `msg` appears after the retained cap.
- [x] Implement bounded scanner use in `collectRawSessionDataResponse`.
- [x] Preserve bounded retained body memory and cancellation behavior.
- [x] Run `NetworkErrorBackendTests` and full MavioNetwork package tests.

### Task 4: Diagnostics and Fixture Metadata

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`
- Tests: existing logging/backend tests on both platforms
- Modify: upload timeout fixture tests on both platforms

- [x] Add failing tests proving diagnostic summaries do not include raw backend code strings.
- [x] Replace logger-facing backend code values with presence metadata.
- [x] Add assertions for `coverageNotes` in both upload timeout fixture tests.
- [x] Run focused tests and full relevant test suites.

### Task 5: Documentation and Backlog

**Files:**
- Modify or create local issues under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`
- Modify docs only where they currently contradict implemented behavior.

- [x] Update remediation issue status/wording so agents do not re-open already-settled proactive fallback behavior.
- [x] Create or update backlog issues for raw iOS public session API, Android auth close ownership, Android public refresh internals, Android suspend decoder, Android standalone reproducibility, and Android canonical fixture governance.
- [x] Keep URL/host/path/baseURL defense items out of this remediation.

### Task 6: Final Verification and Review

- [x] Run iOS package tests.
- [x] Run Android `:mavio-network:check`.
- [x] Run backend smoke focused tests.
- [x] Run CI validator and fixture mirror validator.
- [x] Run `git diff --check` in touched repos.
- [x] Dispatch read-only subagent reviewers for runtime/parity/regression.
