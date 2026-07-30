# Network Runtime Review Remediation Round 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the independently confirmed runtime P1/P2 findings from the latest dual-platform review.

**Architecture:** Preserve existing state machines and public APIs. Move each missing linearization into the smallest existing ownership boundary: Android mailbox terminal admission, Android continuation publication, iOS redirect-discard identity, and iOS relay callback admission.

**Tech Stack:** Kotlin coroutines/OkHttp/JUnit 5; Swift concurrency/URLSession/XCTest.

## Global Constraints

- Keep accepted Option A for permanently rejecting custom coroutine dispatchers.
- Do not add threads, queues, dependencies, or public API.
- Do not change deferred URL/host/path/baseURL defense or other excluded policy items.
- TDD RED must reproduce the exact production interleaving before implementation.

---

### Task 1: Android terminal success arbitration

**Files:** `UploadProgressMailbox.kt`, `EndpointPipeline.kt`, `NetworkPipelineTest.kt`

- [x] Add a real-client test where `1.0` starts, caller cancellation arrives, callback completes, and the decoded success remains the result.
- [x] Run the test against current code and record cancellation as RED.
- [x] Add the minimum terminal-admission ownership needed to make post-admission waiting non-cancellable while retaining pre-admission cancellation.
- [x] Run focused progress ownership tests and review fatal/cancellation paths.

### Task 2: Android failed continuation publication

**Files:** `OkHttpNetworkTransport.kt`, `OkHttpTransportTest.kt`

- [x] Add a one-shot rejecting-dispatcher test on an actual failed request.
- [x] Record the current timeout/hang as RED.
- [x] Retry the already-reserved failure token once using the existing success-publication pattern.
- [x] Run the full `OkHttpTransportTest` suite and independent review.

### Task 3: iOS redirect identity and callback admission

**Files:** `URLSessionSafetyDelegates.swift`, `URLSessionDelegateRouter.swift`, `NetworkProgressRelay.swift`, `NetworkPipelineTests.swift`

- [x] Add a redirect-policy test with equal task identifiers from distinct sessions and record cross-consumption as RED.
- [x] Key redirect discard state by session/task identity with deterministic release.
- [x] Add a relay test proving callback-start/cancellation arbitration and cross-thread reentrant cancellation safety.
- [x] Keep callback-start admission under the relay lock while executing user code outside it, then run focused tests.

### Task 4: Full verification

- [x] Run iOS package tests and app network wiring tests.
- [x] Run Android network and app-networking focused/full test/check gates.
- [x] Run contract/fixture checks through the platform gates and `git diff --check`.
- [x] Obtain independent read-only reviews and close all four issues.
