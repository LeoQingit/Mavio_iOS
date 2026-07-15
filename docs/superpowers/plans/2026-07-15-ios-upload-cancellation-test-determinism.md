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

- [x] Rewrite the existing test so it waits for
  `waitUntilReadyToFinish(timeout:)`, cancels `uploadTask`, releases the protocol,
  awaits the task, and asserts `CancellationError` plus no recorded `1.0`.
- [x] Remove `MainActorBlockingGate` if `rg` confirms no remaining reference.
- [x] Run the focused rewritten test and record GREEN on current production code.
- [ ] Temporarily remove `uploadTask.cancel()` from the rewritten test; release
  the protocol and require deterministic RED because the task succeeds and
  records terminal `1.0`; restore the cancellation call exactly and rerun GREEN.
  Do not commit the mutation.
- [x] Run the rewritten test 30 sequential times with `--skip-build`; require
  `30/30` pass.
- [x] Run adjacent controls:
  `testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress`,
  `testURLSessionUploadWithProgressCompletesAndReportsProgress`, and
  `testUploadProgressReporterDoesNotFinishAfterCancel`.
- [x] Update all three historical references from the old XCTest name to the new
  exact name.
- [ ] Run `swift test --package-path Packages/MavioNetwork`, then
  `MAVIO_SKIP_ANDROID=1 Scripts/run-network-unit-tests.sh`; record package,
  required-filter, backend-smoke, and Simulator counts.
- [x] Commit the package test change, advance the iOS parent gitlink with the
  documentation updates, and verify production source diff is empty.
- [ ] Generate task review packages for both repositories and require an
  independent reviewer to approve spec compliance and test quality.

## 2026-07-15 evidence and open requirement

- Package commit `3ac1b63` rewrites the test at the observable protocol boundary
  and removes the unused `MainActorBlockingGate`; production source diff is
  empty.
- Focused GREEN passed, the focused `--skip-build` loop passed `30/30`, adjacent
  controls passed `3/3`, and the full package passed `646/646`.
- The superseded `reporter.finish()`-before-cancellation-check mutation compiled
  and passed because cancellation at the selected URLProtocol boundary stops the
  active collector before either ordering can be reached. The accepted proof is
  now a pure-test mutation that temporarily omits `uploadTask.cancel()` and must
  fail with successful completion plus terminal progress `1.0`.
- `MAVIO_SKIP_ANDROID=1 Scripts/run-network-unit-tests.sh` passed package
  `646/646`, all `38` required filters, and backend smoke `26/26`, then failed
  before any Simulator test executed because the simulator test runner launch
  returned Mach error `-308`. The mutation requirement, the Simulator gate, and
  independent review remain open.
