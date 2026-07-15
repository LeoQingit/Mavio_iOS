# Make iOS late upload cancellation coverage deterministic

Status: in-progress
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
- [ ] Temporarily omitting `uploadTask.cancel()` makes the rewritten test fail
  deterministically with success and terminal progress `1.0`.
- [ ] Focused repetition, adjacent controls, full package, required filters,
  backend smoke, and dedicated Simulator gates pass.
- [ ] Independent review reports no unresolved Critical, Important, or Minor
  finding.

## Decision resolution

The original production-ordering mutation could not distinguish this test
boundary because cancellation stops the active collector before either ordering
is reached. The accepted pure-test mutation instead removes
`uploadTask.cancel()` temporarily. Releasing the protocol must then complete the
upload successfully and emit `1.0`, proving that the cancellation call is the
cause of both asserted outcomes without changing production code. The dedicated
Simulator gate still needs a clean rerun after the earlier environment launch
failure (`NSMachErrorDomain -308`, simulator server died). See
`.superpowers/sdd/2026-07-15-ios-upload-cancel-task-1-report.md`.
