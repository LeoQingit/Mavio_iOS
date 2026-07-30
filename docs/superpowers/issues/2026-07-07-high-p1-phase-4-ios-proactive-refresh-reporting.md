Status: ready-for-agent

## What to build

Fix iOS proactive `.refreshable` auth refresh so `AuthSessionReuseRefreshFailure` with a non-`NetworkError` refresh failure is reported consistently with explicit refresh, allowing production auth invalidation to run.

## Acceptance criteria

- [ ] A proactive refresh failure with no usable token and non-`NetworkError` refresh error reports refresh failure.
- [ ] Explicit refresh behavior remains unchanged.
- [ ] The protected request still fails with the correct network error after reporting.

## Blocked by

None - can start immediately.
