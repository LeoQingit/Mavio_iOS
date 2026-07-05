Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Make Android app token writes advance session generation so an older in-flight refresh result cannot overwrite a newer login/manual token write.

## Acceptance criteria

- [ ] Android test proves a stale refresh result does not overwrite a newer token write.
- [ ] `UserCore.updateToken` advances `sessionGeneration`.
- [ ] Successful `updateTokenIfSessionGeneration` also advances `sessionGeneration`.
- [ ] Focused `AppAuthSessionCoordinatorTest` passes.
- [ ] Spec/parity and code-quality reviewers approve.

## Blocked by

None - can start immediately.
