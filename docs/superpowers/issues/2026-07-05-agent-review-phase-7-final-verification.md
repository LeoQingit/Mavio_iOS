Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Run final validators, focused changed-area tests, diff checks, and multi-agent read-only review after phases 1-6 complete.

## Acceptance criteria

- [ ] iOS and Android CI validators pass.
- [ ] Android wrapper, dependency-verification, and fixture mirror validators pass.
- [ ] Focused iOS and Android changed-area tests pass.
- [ ] Diff checks pass in all four worktrees.
- [ ] Final multi-agent review reports no unresolved Critical or High issues.

## Blocked by

- `2026-07-05-agent-review-phase-1-android-token-generation.md`
- `2026-07-05-agent-review-phase-2-android-borrowed-auth-capabilities.md`
- `2026-07-05-agent-review-phase-3-ios-terminal-401-reporting.md`
- `2026-07-05-agent-review-phase-4-pins-and-review-docs.md`
- `2026-07-05-agent-review-phase-5-security-and-cancellation-mediums.md`
- `2026-07-05-agent-review-phase-6-test-quality-debt.md`
