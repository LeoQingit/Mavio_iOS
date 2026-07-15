# iOS Upload Cancellation Test Determinism Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace one nondeterministic iOS URLSession upload cancellation test with a deterministic public-behavior regression while leaving production runtime code unchanged.

**Architecture:** Reuse `BeforeFinishPausingUploadURLProtocol`, whose pause occurs after response headers/body delivery and before URLProtocol completion. Cancel at that boundary, release the protocol for cleanup, and assert cancellation plus no terminal progress; remove the now-unused MainActor gate.

**Tech Stack:** Swift 6, XCTest, Foundation URLProtocol/URLSession, Swift Package Manager.

## Global Constraints

- Modify tests and test-name documentation only; production Swift sources must remain byte-identical.
- Do not add TaskLocal/global hooks, sleeps, delays, constructor seams, or test-only production APIs.
- Use the real managed URLSession and URLProtocol integration path.
- Preserve current success-versus-cancellation linearization and terminal progress semantics.
- The committed tree must not contain the temporary RED mutation.

---

### Task 1: Stabilize late upload cancellation coverage

**Files:**

- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `docs/network-review/2026-06-28-missing-test-checklist.md`
- Modify: `docs/superpowers/issues/2026-06-28-network-upload-progress-final-timing-parity.md`
- Modify: `docs/superpowers/issues/2026-06-20-network-production-hardening.md`
- Modify: `docs/superpowers/issues/2026-07-15-ios-upload-cancellation-test-determinism.md`
- Modify: `docs/superpowers/plans/2026-07-15-ios-upload-cancellation-test-determinism.md`
- Modify gitlink: `Packages/MavioNetwork`

**Interfaces:**

- Consumes: `BeforeFinishPausingUploadURLProtocol.state` and `ProgressRecorder`.
- Produces: exact XCTest name `testURLSessionUploadCancellationAfterResponseBodyBeforeCompletionDoesNotEmitFinalProgress`.

- [ ] Rewrite the existing test so it waits for
  `waitUntilReadyToFinish(timeout:)`, cancels `uploadTask`, releases the protocol,
  awaits the task, and asserts `CancellationError` plus no recorded `1.0`.
- [ ] Remove `MainActorBlockingGate` if `rg` confirms no remaining reference.
- [ ] Run the focused rewritten test and record GREEN on current production code.
- [ ] Temporarily move `reporter.finish()` before `Task.checkCancellation()` in
  `NetworkSession.swift`; rerun the focused test and require RED for success or
  terminal `1.0`; restore the file exactly and rerun GREEN. Do not commit the
  mutation.
- [ ] Run the rewritten test 30 sequential times with `--skip-build`; require
  `30/30` pass.
- [ ] Run adjacent controls:
  `testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress`,
  `testURLSessionUploadWithProgressCompletesAndReportsProgress`, and
  `testUploadProgressReporterDoesNotFinishAfterCancel`.
- [ ] Update all three historical references from the old XCTest name to the new
  exact name.
- [ ] Run `swift test --package-path Packages/MavioNetwork`, then
  `MAVIO_SKIP_ANDROID=1 Scripts/run-network-unit-tests.sh`; record package,
  required-filter, backend-smoke, and Simulator counts.
- [ ] Commit the package test change, advance the iOS parent gitlink with the
  documentation updates, and verify production source diff is empty.
- [ ] Generate task review packages for both repositories and require an
  independent reviewer to approve spec compliance and test quality.
