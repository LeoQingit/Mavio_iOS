Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

Restore public iOS `CoordinatedAuthSession` refresh behavior when `AuthSessionRefreshResult` uses the default nil `refreshID`, while preserving ID-backed commit authorization for app-owned staged refreshes.

## Acceptance criteria

- [x] `CoordinatedAuthSessionTests/testCoordinatedAuthSessionStagesRefreshAndCommitsOnce` passes with nil `refreshID`.
- [x] Nil `refreshID` commits only while the session is open and the flight is still valid.
- [x] Non-nil `refreshID` commits still require the existing authorization path.
- [x] Close/commit concurrency tests continue to pass.
- [x] Loaded refresh results are always either committed or discarded when a session closes after load or after commit authorization.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests/testCoordinatedAuthSessionStagesRefreshAndCommitsOnce` failed with `TokenRefreshFlightError(... underlying: Swift.CancellationError(), stage: ...refresh ...)`.
- GREEN: `swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests/testCoordinatedAuthSessionStagesRefreshAndCommitsOnce` passed, 1 test / 0 failures.
- RED: `swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests/testClosingNilRefreshIDSessionAfterCommitAuthorizationDiscardsLoadedResult` failed before the discard fix with `discardCallCount` 0 instead of 1.
- GREEN: `swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests` passed, 17 tests / 0 failures.
- GREEN: `swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests` passed, 24 tests / 0 failures.
- REVIEW: Two subagent review rounds were used; first round found the post-load close/discard gap and test observability gaps, both fixed and covered.

## Blocked by

None - can start immediately.
