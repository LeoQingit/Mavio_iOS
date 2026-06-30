Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Make iOS `AppAuthSessionCoordinator` discard exact staged refresh results by `refreshID`, remove the staged-session cap fallback, and clear staged results when refresh failure invalidates the session.

## Acceptance criteria

- [x] `discardLoadedSession(_:)` removes only the staged entry for `result.refreshID`.
- [x] Committing a discarded, repeated, missing, or nil `refreshID` result is stale.
- [x] Discard after commit is a no-op and does not change `userCore`.
- [x] `handleRefreshFailure()` clears staged refresh results.
- [x] The cap constant, purge helper, and cap behavior test are removed.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-ios-network.md`

## Completion

- Implemented in `mavio_ios` at `a8e44bf516d4cc2253564578cc4bbd3963bcc5de`, with `Packages/MavioNetwork` pinned to `949ee49bff5678444d797ae11f89f8ab1ae05047`.
- Verified with `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests`: `** TEST SUCCEEDED **`.
