Status: ready-for-agent

## What to build

Fix Android reactive 401 handling so direct `AuthSessionRefreshing` refresh transport failures are surfaced instead of being converted to terminal Unauthorized.

## Acceptance criteria

- [ ] Direct reactive `ForceRefresh` throwing `NetworkError.RequestFailed` propagates that exact error.
- [ ] Unauthorized refresh failures still report auth failure and end as terminal Unauthorized.
- [ ] Cancellation and fatal JVM errors still escape.

## Blocked by

None - can start immediately.
