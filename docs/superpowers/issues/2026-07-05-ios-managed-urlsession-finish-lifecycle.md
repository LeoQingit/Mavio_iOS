Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Preserve iOS `ManagedURLSession.finishTasksAndInvalidate()` semantics after the owner is released. Once a managed URLSession enters the finishing state, `deinit` must not upgrade it to `invalidateAndCancel()`.

## Acceptance criteria

- [x] A focused SwiftPM test first fails against current behavior by expecting deinit after finish to avoid cancel.
- [x] `ManagedURLSession` leaves `.finishing` as a non-cancel terminal state while keeping explicit `invalidateAndCancel()` able to cancel.
- [x] Existing explicit finish-then-cancel behavior remains covered.
- [x] Focused `NetworkPipelineTests` pass.
- [x] Full `swift test --package-path Packages/MavioNetwork` passes.

## Completion notes

- Implemented in `Packages/MavioNetwork` with `ManagedURLSession` preserving graceful finish semantics on deinit.
- Added focused lifecycle regression coverage for finish-on-deinit and explicit cancel-after-finish.
- Verified with focused tests and the full MavioNetwork package test suite during the July 5 remediation run.

## Blocked by

None - can start immediately.
