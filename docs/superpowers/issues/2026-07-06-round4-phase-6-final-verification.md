## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: ready
Label: ready-for-afk

Run final verification, refresh cross-repo pins once after substantive commits, and dispatch read-only multi-agent review for the implemented scope.

## Acceptance criteria

- [ ] iOS `Packages/MavioNetwork` tests pass.
- [ ] iOS backend smoke tests pass.
- [ ] iOS network CI validator passes.
- [ ] Android network/app tests pass.
- [ ] Android network CI validator passes.
- [ ] Standalone `mavio-network` strict-mode gate probe passes.
- [ ] Read-only multi-agent review reports no unresolved P0/P1/P2 in implemented scope.
- [ ] Cross-repo pins are refreshed once according to the documented non-recursive policy.

## Blocked by

- `2026-07-06-round4-phase-5-docs-issue-metadata-cleanup.md`
