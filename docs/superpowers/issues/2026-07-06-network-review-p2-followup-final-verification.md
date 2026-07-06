## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: ready-for-review
Label: review

Run final verification and read-only review for the P2 follow-up batch.

## Acceptance criteria

- [ ] iOS `MavioNetwork` package tests pass.
- [ ] iOS `NetworkWiringTests` pass.
- [ ] iOS network CI validator passes.
- [ ] Android app-networking and network tests pass.
- [ ] Android network CI validator passes.
- [ ] Read-only review reports no unresolved P0/P1/P2 in the implemented scope.
- [ ] Cross-repo pins resolve to the intended release-pair commits.

## Verification notes

Pending final verification.

## Blocked by

- `2026-07-06-p2-followup-android-gemini-forwarded-init-replay.md`
- `2026-07-06-p2-followup-cross-repo-pins.md`
- `2026-07-06-p2-followup-ios-usercore-visibility.md`
- `2026-07-06-p2-followup-docs-governance-cleanup.md`
