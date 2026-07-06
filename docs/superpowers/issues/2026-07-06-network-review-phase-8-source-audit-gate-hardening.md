Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Replace or narrow brittle source-string audit gates where behavior tests can guard the same invariant.

## Acceptance criteria

- [ ] Runtime invariants are covered by behavior tests rather than dead-code/comment-sensitive source scans where practical.
- [ ] CI workflow/source validation remains only for configuration invariants.
- [ ] Affected validators and tests pass.

## Blocked by

- Runtime fix phases that provide the behavior coverage being substituted.
