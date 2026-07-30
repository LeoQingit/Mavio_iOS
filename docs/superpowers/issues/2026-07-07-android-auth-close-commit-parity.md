Status: complete

# Android Auth Close Commit Parity

## What to build

Align Android auth-session close semantics with iOS: a closed session must not commit a loaded refresh result unless the commit has a matching non-nil refresh authorization.

## Acceptance criteria

- [x] Null `refreshID` commit after close is rejected and does not mutate session state.
- [x] Matching non-nil authorized commit can complete through close.
- [x] Existing token refresh coordinator close/cancel tests remain green.

## Blocked by

None - can start immediately.
