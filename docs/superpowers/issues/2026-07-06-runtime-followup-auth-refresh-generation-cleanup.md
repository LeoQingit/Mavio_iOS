## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Status: complete

Make iOS refresh-failure cleanup conditional on the session generation observed by the failing refresh, and verify Android already applies the same generation-bound cleanup semantics.

## Acceptance criteria

- [x] iOS `handleRefreshFailure()` does not clear a newer login session created after the failing refresh observed the old generation.
- [x] iOS only calls login navigation when the conditional session clear succeeds.
- [x] Android coordinator tests confirm matching `clearSessionIfSessionGeneration` behavior.

## Completion notes

- iOS `UserCore` now has generation-conditional session clearing.
- iOS and Android bind the refresh failure gate to the first session generation observed by refresh loading, update that gate only after a successful commit, and clear the binding on discard/failure cleanup.
- Manual `refreshTokenIfNeeded()` failures now report through the same failure gate on both platforms before rethrowing the underlying error; wrapped cancellations are normalized to cancellation and do not notify cleanup.
- Added iOS and Android regressions for skipped cleanup preserving newer login, skipped cleanup allowing newer refresh commit, overlapping cleanup reporting successful clears to waiters, and gate-bound cleanup not clearing a login committed after the loader observed the old generation.
- Focused iOS `NetworkWiringTests`, iOS `MavioNetwork` package tests, Android `mavio-network:test`, and Android app auth tests passed.
- Task 2 re-review approved parity and concurrency semantics.

## Blocked by

None.
