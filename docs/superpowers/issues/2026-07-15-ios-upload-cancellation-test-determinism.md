# Make iOS late upload cancellation coverage deterministic

Status: ready-for-agent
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

- [ ] The test cancels after response headers/body delivery and before
  URLProtocol completion.
- [ ] It deterministically receives `CancellationError` and never records exact
  terminal progress `1.0`.
- [ ] No production test hook, delay, or cancellation semantic change is added.
- [ ] A temporary ordering mutation proves the rewritten test detects terminal
  progress before cancellation.
- [ ] Focused repetition, adjacent controls, full package, required filters,
  backend smoke, and dedicated Simulator gates pass.
- [ ] Independent review reports no unresolved Critical, Important, or Minor
  finding.

## Blocked by

None.
