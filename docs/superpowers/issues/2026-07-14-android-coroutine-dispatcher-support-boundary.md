# Define the Android coroutine dispatcher support boundary

Status: complete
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

- [x] Transport success and failure publication invoke the caller dispatcher once; no Mavio same-token retry remains.
- [x] Upload-progress state waiters use one stable resume operation and no internal token retry.
- [x] Closed standard executor tests prove success cancellation, failure preservation, and terminal-progress cleanup.
- [x] Source-policy sentinels and all behavioral regressions are mandatory in `requiredNetworkTests`.
- [x] The Android network contract documents arbitrary throwing custom dispatchers as unsupported.
- [x] Focused and full Android gates pass, followed by independent review.

## Blocked by

None.

## Resolution

Transport publication and upload-progress waiters now use one stable resume operation, with standard closed-executor behavior covered and arbitrary throwing custom dispatchers explicitly outside the supported boundary (`491b86b..5983e13..1215a53`, governance `1215a53..af97bce`).

## Verification

Focused RED/GREEN tests, source-policy sentinels, required gates, and the full Android network suite passed; all task reviews were clean after test-isolation corrections.
