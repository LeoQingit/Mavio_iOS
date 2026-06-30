Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Make Android `AppAuthSessionCoordinator` discard exact staged refresh results by `refreshID`, remove the staged-session cap fallback, and clear staged results on refresh failure and close.

## Acceptance criteria

- [ ] `discardLoadedSession(result)` removes only the staged entry for `result.refreshID`.
- [ ] Committing a discarded, repeated, missing, or nil `refreshID` result is stale.
- [ ] Discard after commit is a no-op and does not change `userCore`.
- [ ] `handleRefreshFailure()`, `close()`, and `closeAndDrain()` clear staged refresh results.
- [ ] The cap constant, purge helper, and cap behavior test are removed.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-android-network.md`
