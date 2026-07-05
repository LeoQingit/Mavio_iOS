Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Make the iOS raw `URLSession.bytes` fallback cancel its underlying task whenever local response body limits terminate collection before EOF.

## Acceptance criteria

- [ ] A failing SwiftPM test proves the raw no-router path does not cancel today on content-length terminal limit.
- [ ] A failing SwiftPM test proves the raw no-router path does not cancel today on streaming collection limit.
- [ ] `NetworkSession.swift` cancels `bytes.task` before each local early throw.
- [ ] Focused SwiftPM tests pass.

## Blocked by

None - can start immediately.
