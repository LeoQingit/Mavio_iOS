Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Run focused cross-platform verification after all implementation slices land and confirm no cap fallback or unrelated staged files remain.

## Acceptance criteria

- [ ] iOS focused package tests pass.
- [ ] Available iOS app auth tests pass or the exact environment limitation is recorded.
- [ ] Android network focused tests pass.
- [ ] Android app networking focused tests pass.
- [ ] `rg` finds no `maxStagedLoadedSessionCount`, `MaxStagedLoadedSessionCount`, or `purgeStagedLoadedSessionsIfNeeded` in production or relevant tests.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-ios-network.md`
- `2026-06-30-auth-refresh-precommit-discard-ios-app.md`
- `2026-06-30-auth-refresh-precommit-discard-android-network.md`
- `2026-06-30-auth-refresh-precommit-discard-android-app.md`
