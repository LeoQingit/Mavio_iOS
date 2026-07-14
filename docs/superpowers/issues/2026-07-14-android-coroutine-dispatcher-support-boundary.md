# Define the Android coroutine dispatcher support boundary

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-android-coroutine-dispatcher-support-boundary-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-android-coroutine-dispatcher-support-boundary.md`
- Evidence: `.superpowers/sdd/validation-double-dispatch-rejection.md`

## What to build

Remove Mavio's partial manual retry of rejected continuation publication while
preserving the kotlinx-defined behavior of standard coroutine dispatchers,
including closed executor adapters. Make the support boundary executable through
transport, upload-progress, required-gate, and contract regressions.

## Acceptance criteria

- [ ] Transport success and failure publication invoke the caller dispatcher once; no Mavio same-token retry remains.
- [ ] Upload-progress state waiters use one stable resume operation and no internal token retry.
- [ ] Closed standard executor tests prove success cancellation, failure preservation, and terminal-progress cleanup.
- [ ] Source-policy sentinels and all behavioral regressions are mandatory in `requiredNetworkTests`.
- [ ] The Android network contract documents arbitrary throwing custom dispatchers as unsupported.
- [ ] Focused and full Android gates pass, followed by independent review.

## Blocked by

None - can start immediately.
