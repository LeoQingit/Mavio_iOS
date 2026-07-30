Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Restore the Android network auth refresh discard callback and make `TokenRefreshCoordinator` call it under `NonCancellable` only for loaded results that fail or cancel before `beginCommitIfObserved` succeeds.

## Acceptance criteria

- [x] `AuthSessionRefreshLoading`, `AuthSessionRefreshCallbacks`, and `CoordinatedAuthSession` expose and forward `discardLoadedSession`.
- [x] Pre-commit cancellation after load calls discard and does not commit.
- [x] Cancellation after commit begins does not call discard.
- [x] Commit failures after commit begins remain `TokenRefreshFailureStage.Commit`.
- [x] Focused `TokenRefreshCoordinatorTest` passes.

## Blocked by

None - can start immediately.

## Completion

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Implemented in `mavio_android/mavio-network` ending at `735890d3b6dde6c8274166662448881e9c470b1a`.
- Added regressions for non-cooperative pre-commit discard, ordinary discard failure preservation, close-and-drain discard completion, and fatal discard `Error` surfacing.
- Verified with `./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest --rerun-tasks`: `BUILD SUCCESSFUL`.
