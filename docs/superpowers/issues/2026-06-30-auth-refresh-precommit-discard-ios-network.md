Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Restore the iOS network auth refresh discard callback and make `TokenRefreshCoordinator` call it only for loaded results that fail or cancel before `beginCommitIfObserved` succeeds.

## Acceptance criteria

- [x] `AuthSessionRefreshLoading`, `AuthSessionRefreshCallbacks`, and `CoordinatedAuthSession` expose and forward `discardLoadedSession`.
- [x] Pre-commit cancellation after load calls discard and does not commit.
- [x] Cancellation after commit begins does not call discard.
- [x] Commit failures after commit begins remain `TokenRefreshFlightFailureStage.commit`.
- [x] Focused `TokenRefreshCoordinatorTests` pass.

## Blocked by

None - can start immediately.

## Completion

- Implemented in `mavio_ios/Packages/MavioNetwork` ending at `949ee49bff5678444d797ae11f89f8ab1ae05047`.
- Verified with `swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter TokenRefreshCoordinatorTests`: 22 tests, 0 failures.
