Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Make Android app token writes advance session generation so an older in-flight refresh result cannot overwrite a newer login/manual token write.

## Acceptance criteria

- [x] Android test proves a stale refresh result does not overwrite a newer token write.
- [x] `UserCore.updateToken` advances `sessionGeneration`.
- [x] Successful `updateTokenIfSessionGeneration` also advances `sessionGeneration`.
- [x] Focused `AppAuthSessionCoordinatorTest` passes.
- [x] Spec/parity and code-quality reviewers approve.

## Completion notes

- Implemented in Android root commits `642f560`, `97fd641`, `deda7a0`, `78e56e6`, and follow-up overlap cleanup gate commit `6edf201`.
- Follow-up overlap cleanup gating was covered by a final verification test after review found the remaining concurrent failure-clear race.
- Focused Android app-networking tests passed with dependency verification enabled.

## Blocked by

None - can start immediately.
