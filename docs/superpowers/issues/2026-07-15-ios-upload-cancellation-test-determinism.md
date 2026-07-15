# Make iOS late upload cancellation coverage deterministic

Status: needs-info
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
- [ ] A temporary ordering mutation proves the rewritten test detects terminal
  progress before cancellation.
- [ ] Focused repetition, adjacent controls, full package, required filters,
  backend smoke, and dedicated Simulator gates pass.
- [ ] Independent review reports no unresolved Critical, Important, or Minor
  finding.

## Blocked by

The required mutation proof is incompatible with the selected pure-test boundary:
at `waitUntilReadyToFinish`, `ResponseBodyLimitCollector.collect` is still active,
and cancelling `uploadTask` invokes its cancellation handler, which cancels the
underlying URLSession task before `collectedUpload` reaches the existing ordering.
Moving `reporter.finish()` before `Task.checkCancellation()` therefore still
passed the focused test on 2026-07-15. The authoritative iOS gate also reached
an environment launch failure (`NSMachErrorDomain -308`, simulator server died)
after package and backend-smoke phases passed. See
`.superpowers/sdd/2026-07-15-ios-upload-cancel-task-1-report.md`.
