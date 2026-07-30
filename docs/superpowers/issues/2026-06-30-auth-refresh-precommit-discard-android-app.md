Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Make Android `AppAuthSessionCoordinator` discard exact staged refresh results by `refreshID`, remove the staged-session cap fallback, and clear staged results on refresh failure and close.

## Acceptance criteria

- [x] `discardLoadedSession(result)` removes only the staged entry for `result.refreshID`.
- [x] Committing a discarded, repeated, missing, or nil `refreshID` result is stale.
- [x] Discard after commit is a no-op and does not change `userCore`.
- [x] `handleRefreshFailure()`, `close()`, and `closeAndDrain()` clear staged refresh results.
- [x] The cap constant, purge helper, and cap behavior test are removed.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-android-network.md`

## Completion

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Implemented in `mavio_android` at `6ed3c0210190b07044a06848c27d1cb1491b27a9`, with follow-up test coverage at `3f3d5d9a5554f049242067ff1b32a87f69018c13`.
- Final Android root pin `fb2d28a8695e0b73fe94c8571ca3af8ac5d9b2e7` points `mavio-network` at `735890d3b6dde6c8274166662448881e9c470b1a`.
- Verified with `./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest --rerun-tasks`: `BUILD SUCCESSFUL`.
