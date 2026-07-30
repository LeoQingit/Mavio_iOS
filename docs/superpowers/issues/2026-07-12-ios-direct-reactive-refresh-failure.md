# Preserve iOS direct reactive refresh failures

Status: complete

## What to build

Make direct reactive 401 refresh surface refresh transport failures consistently with coordinated iOS refresh and Android instead of replacing them with the original unauthorized response.

## Acceptance criteria

- [x] A direct force-refresh `RequestFailed` remains `RequestFailed`.
- [x] A true terminal auth refresh result still returns the original unauthorized response and follows existing invalidation policy.
- [x] Cancellation and fatal errors retain their current propagation.

## Blocked by

None - can start immediately.
