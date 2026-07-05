Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Preserve iOS `ManagedURLSession.finishTasksAndInvalidate()` semantics after the owner is released. Once a managed URLSession enters the finishing state, `deinit` must not upgrade it to `invalidateAndCancel()`.

## Acceptance criteria

- [ ] A focused SwiftPM test first fails against current behavior by expecting deinit after finish to avoid cancel.
- [ ] `ManagedURLSession` leaves `.finishing` as a non-cancel terminal state while keeping explicit `invalidateAndCancel()` able to cancel.
- [ ] Existing explicit finish-then-cancel behavior remains covered.
- [ ] Focused `NetworkPipelineTests` pass.
- [ ] Full `swift test --package-path Packages/MavioNetwork` passes.

## Blocked by

None - can start immediately.
