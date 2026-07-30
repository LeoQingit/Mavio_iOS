# Make iOS late upload cancellation coverage deterministic

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-ios-upload-cancellation-test-determinism-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-ios-upload-cancellation-test-determinism.md`
- Diagnosis: `.superpowers/sdd/2026-07-15-ios-upload-cancel-flake-diagnosis.md`

## What to build

Replace the MainActor-based race in the late URLSession upload cancellation test
with a deterministic response-body-before-completion boundary, without changing
production runtime behavior.

## Acceptance criteria

- [x] The test cancels after response headers/body delivery and before
  URLProtocol completion.
- [x] It deterministically receives `CancellationError` and never records exact
  terminal progress `1.0`.
- [x] No production test hook, delay, or cancellation semantic change is added.
- [x] Temporarily omitting `uploadTask.cancel()` makes the rewritten test fail
  deterministically with success and terminal progress `1.0`.
- [x] Focused repetition, adjacent controls, full package, required filters,
  backend smoke, and dedicated Simulator gates pass.
- [x] Independent review reports no unresolved Critical, Important, or Minor
  finding.

## Decision resolution

The original production-ordering mutation could not distinguish this test
boundary because cancellation stops the active collector before either ordering
is reached. The accepted pure-test mutation instead removed
`uploadTask.cancel()` temporarily. Releasing the protocol completed the upload
successfully and emitted exact terminal progress `1.0`: the focused test exited
1 with both `Expected cancellation` and the
`XCTAssertFalse(recorder.values.contains(1))` assertion failing. Restoring the
call returned the focused test to GREEN.

Fresh verification passed the restored focused test, 30/30 sequential focused
repetitions, all 3 adjacent controls, the full package at 646/646, all 38/38
required filters, BackendSmoke at 26/26, and the dedicated Simulator gate at
201/201 (183 `NetworkWiringTests` plus 18
`RealBackendConfigurationTests`). The authoritative gate exited 0; logs are in
`.network-test-logs/unit/20260715-112244-95816/`. A first full-package logging
wrapper disclosed a zsh-only mistake (`status` is read-only) after its underlying
646/646 run; the corrected wrapper reran the package and exited 0 at 646/646.
Independent review is the only remaining acceptance criterion. See
`.superpowers/sdd/2026-07-15-ios-upload-cancel-task-1-report.md`.

The earlier root commit `1a1d53c` used the premature subject
`docs: close deterministic upload cancellation test` while this issue still had
open verification criteria. Its scoped payload was valid, but the subject was
not authoritative. History is intentionally retained; commits `1031f60` and
`a199f55` record the corrected decision and completed verification state.

Two independent reviewers approved the final range through `9406a7f` with
`0 Critical / 0 Important / 0 Minor`. They independently verified the test
semantics, mutation proof, gate evidence, package cleanliness, and corrected
historical filter.
