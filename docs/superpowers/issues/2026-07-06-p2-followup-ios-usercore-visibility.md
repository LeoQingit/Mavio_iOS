## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: ready
Label: ready-for-afk

Keep the iOS placeholder session store internal so callers use `MavioAPIClient.commitAuthSession(...)` instead of coupling directly to mutable `UserCore`.

## Acceptance criteria

- [ ] `UserCore` is no longer declared as public API.
- [ ] Existing app auth/session wiring still compiles and tests pass.
- [ ] A source-shape test guards against re-exposing `public actor UserCore`.

## Blocked by

None - can start immediately.
