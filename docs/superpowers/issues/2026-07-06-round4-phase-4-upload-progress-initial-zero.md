## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: ready
Label: ready-for-afk

Close the upload-progress contract gap by proving or implementing iOS production-path initial `0.0` progress behavior so the shared fixture is not only protected by a fake session path.

## Acceptance criteria

- [ ] iOS has a production-path upload progress test that asserts initial `0.0`.
- [ ] If production code changes are needed, cancellation/failure paths still do not emit terminal `1.0`.
- [ ] iOS upload progress fixture tests and Android runtime contract fixture tests pass.
- [ ] Any platform difference is documented only if the preferred production-path contract is not viable.

## Blocked by

- `2026-07-06-round4-phase-2-ios-app-owned-session-ownership.md`
