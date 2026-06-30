# iOS Upload Final Progress After Endpoint Success Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ensure iOS endpoint uploads emit terminal progress `1.0` only after endpoint success.

**Architecture:** Keep `URLSessionNetworkSession` responsible for byte-level intermediate progress. Move endpoint-level final completion progress to `EndpointPipeline` after status-code validation, response body limit enforcement, and decoding all succeed.

**Tech Stack:** Swift, XCTest, SwiftPM package `Packages/MavioNetwork`.

---

### Task 1: Add Failing Endpoint Upload Progress Tests

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add a URLSession-backed endpoint upload HTTP failure test that records progress and asserts `1.0` is absent.
- [x] Add a URLSession-backed endpoint upload decode failure test that records progress and asserts `1.0` is absent.
- [x] Run the focused tests and verify they fail because current code reports terminal `1.0`.

### Task 2: Move Final Progress To Endpoint Success

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify as needed: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`

- [x] Keep `URLSessionNetworkSession.upload` behavior unchanged and suppress transport terminal `1.0` at the endpoint progress relay.
- [x] Add a pipeline-level final progress call after `decodeAndLogFailure` succeeds.
- [x] Preserve cancellation/failure cleanup so queued progress callbacks are released.

### Task 3: Verify And Close

**Files:**
- Modify: `docs/superpowers/issues/2026-06-30-ios-upload-final-progress-after-endpoint-success.md`

- [x] Run focused Swift tests covering success, HTTP failure, decode failure, and cancellation.
- [x] Mark acceptance criteria complete.
- [x] Commit iOS package changes and issue/plan docs separately as needed.
