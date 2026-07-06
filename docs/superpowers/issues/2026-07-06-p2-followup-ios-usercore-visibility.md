## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: complete
Label: complete

Keep the iOS placeholder session store internal so callers use `MavioAPIClient.commitAuthSession(...)` instead of coupling directly to mutable `UserCore`.

## Acceptance criteria

- [x] `UserCore` is no longer declared as public API.
- [x] Existing app auth/session wiring still compiles and tests pass.
- [x] A source-shape test guards against re-exposing `public actor UserCore`.

## Completion notes

- iOS commit: `da8c4b275e0dd93e0c3f04206acc2ec0dad55678`.
- `NetworkWiringTests.testAppNetworkingImplementationTypesAreNotPublic` now includes `UserCore`.
- `NetworkWiringTests` passed after the visibility change.
- The same test suite also locks Gemini forwarded init as `ReplaySafe` with disabled transport retry in `4c9c516f7cf029ccd125d7a7e957a19a7dcd126e`.

## Blocked by

None - can start immediately.
