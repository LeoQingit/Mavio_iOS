# Preserve committed refresh token when replay budget is exhausted

Status: complete

## What to build

When Android successfully commits a refreshed token but cannot replay the request because the shared retry budget is exhausted, return the terminal request outcome without invalidating the newly committed session.

## Acceptance criteria

- [x] A newly committed token is retained when replay cannot start because its budget is exhausted.
- [x] The existing old-token first-401 exhausted-budget terminal invalidation behavior remains unchanged.
- [x] Focused tests distinguish the two paths through observable session state.

## Blocked by

None - can start immediately.
