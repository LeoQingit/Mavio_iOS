# Runtime Fatal, Resource, and Auth Closeout Implementation Plan

Status: complete

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix one Android P1 and three P2 runtime defects involving fatal dominance, snapshot ownership, decoder classification, and iOS terminal auth reporting.

**Architecture:** Keep fixes at the existing ownership and classification boundaries. Android tasks are independent tracer bullets; the iOS task changes only the exhausted-budget terminal-report decision. No public API or new retry state is introduced.

**Tech Stack:** Kotlin, coroutines, OkHttp, JUnit/Kotlin Test, Swift Concurrency, XCTest/Swift Testing.

## Global Constraints

- No new public API.
- No additional transport or auth attempts.
- Preserve ordinary socket-failure versus progress-cancellation behavior.
- Preserve cancellation identity when no nested fatal exists.
- Preserve the accepted proactive-refresh amplification policy.
- Follow strict RED, GREEN, REFACTOR order.
- Do not stage or commit unless the user explicitly requests it.

---

### Task 1: Android transport fatal arbitration

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] Add a real-transport regression with a blocked managed progress observer, a response body that throws a named fatal, and a late observer cancellation. Assert the exact fatal instance.
- [ ] Run the single test and record the expected RED: cancellation is observed instead of the fatal.
- [ ] Change final failure arbitration so any already-selected fatal wins before managed/raw nonfatal failures; retain existing ownership for distinct late fatals.
- [ ] Run the new test plus socket-failure/progress-cancellation and fatal ownership controls; expect PASS.
- [ ] Run the complete `OkHttpTransportTest` suite.

### Task 2: Android snapshot half-initialization cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Use the existing fingerprint hook to throw the same custom `Error` during the second fingerprint after copy. Assert fatal identity, directory removal, and full budget reuse.
- [ ] Run the single test and record the expected RED: the snapshot remains or the next reservation is rejected.
- [ ] Move pre-guard reservation and directory cleanup under a `Throwable`-covering owner; preserve fatal identity if cleanup fails.
- [ ] Run the new test and existing snapshot cancellation, mutation, budget, and cleanup controls; expect PASS.

### Task 3: Android decoder cancellation with nested fatal

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/ResponseDecoder.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add parameterized cause and suppressed cases asserting fatal identity through direct decode, plus one public `NetworkClient.send` case.
- [ ] Run the focused tests and record the expected RED: `CancellationException` is observed.
- [ ] In the cancellation catch, rethrow `fatalErrorOrNull()` before rethrowing plain cancellation.
- [ ] Run new tests plus plain cancellation and wrapped-fatal controls; expect PASS.

### Task 4: iOS proactive fallback exhausted-budget 401

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Update: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-12-ios-exhausted-retry-first-401-invalidation-design.md`

- [ ] Add a proactive auth session that fails transiently with an old-token fallback for responses `503, 503, 401`. Assert one report, three old-token requests, two sleeps, no force refresh, and terminal unauthorized.
- [ ] Run the single test and record the expected RED: report count is zero.
- [ ] Allow the exhausted-budget first-401 path to report through the proactive failure gate without adding a retry.
- [ ] Correct the earlier spec's claim that `proactiveRefresh.failure == nil` fully matches Android.
- [ ] Run the new test plus direct fallback-401, plain `503/503/401`, replayed-401 exact-once, and cancellation controls; expect PASS.

### Task 5: Full verification and review

**Files:**
- Update the four issue records with RED/GREEN commands and results.
- Update `/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/progress.md`.

- [ ] Run Android `:mavio-network:test --rerun-tasks` and `:mavio-network:check`.
- [ ] Run iOS MavioNetwork `swift test`.
- [ ] Run `git diff --check` in both roots and both network-module repositories.
- [ ] Dispatch independent task reviews and one final cross-platform runtime review; fix all P1/P2 findings and re-run covering tests.

## Verification record

- iOS `swift test`: 623 tests, 0 failures.
- Android isolated focused rerun of the two failures observed under concurrent full-gate load: 2 tests, 0 failures.
- Android final single-worker fresh `test --rerun-tasks check`: 597 tests, 1 existing skip, 0 failures; required tests, JaCoCo verification, and critical coverage targets passed.
- The first concurrent Android full-gate attempt observed one progress-fixture assertion and one refresh-coordinator timeout, then remained alive after failure. It was terminated and both tests passed immediately in an isolated fresh rerun. No speculative production change was made for this non-reproducing load-sensitive result.
- A later single-worker run observed a different existing reentrant close/drain timeout. That exact test passed immediately in isolated fresh execution, and the subsequent identical full gate passed all 597 tests. The coordinator was outside this batch and was not changed without a reproducible product defect.
- `git diff --check` passed in both roots and both network-module repositories.
