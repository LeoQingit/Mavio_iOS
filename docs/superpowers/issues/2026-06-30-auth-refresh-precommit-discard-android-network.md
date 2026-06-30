Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Restore the Android network auth refresh discard callback and make `TokenRefreshCoordinator` call it under `NonCancellable` only for loaded results that fail or cancel before `beginCommitIfObserved` succeeds.

## Acceptance criteria

- [ ] `AuthSessionRefreshLoading`, `AuthSessionRefreshCallbacks`, and `CoordinatedAuthSession` expose and forward `discardLoadedSession`.
- [ ] Pre-commit cancellation after load calls discard and does not commit.
- [ ] Cancellation after commit begins does not call discard.
- [ ] Commit failures after commit begins remain `TokenRefreshFailureStage.Commit`.
- [ ] Focused `TokenRefreshCoordinatorTest` passes.

## Blocked by

None - can start immediately.
