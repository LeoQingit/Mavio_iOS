Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Run final validators, focused tests, pin refresh, and multi-agent read-only review after the remediation phases complete.

## Acceptance criteria

- [ ] iOS and Android validators pass.
- [ ] Focused iOS and Android changed-area tests pass.
- [ ] Cross-repo pins reflect the latest substantive counterpart commits.
- [ ] Four worktrees/subrepos are clean.
- [ ] Final multi-agent review reports no unresolved Critical or High findings.

## Blocked by

- All previous remediation phases.
