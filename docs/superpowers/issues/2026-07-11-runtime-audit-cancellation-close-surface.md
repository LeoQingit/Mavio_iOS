# Foundation Cancellation And Scoped Auth Close

Status: complete
Type: AFK

## What to build

Recognize Foundation-wrapped cancellation, bound completed refresh-commit authorization state, and expose the existing iOS scoped auth-session close operation to ordinary API consumers.

## Acceptance criteria

- [x] Bounded, cycle-safe `NSUnderlyingErrorKey` traversal recognizes nested cancellation only.
- [x] Epoch-retired completed commit IDs are not retained.
- [x] Close-authorized commit completion can be consumed once and is then removed.
- [x] `CoordinatedAuthSession.close()` is publicly callable, idempotent, and scoped.
- [x] Closing one session backed by a shared coordinator does not close sibling scopes.

## Blocked by

None - can start immediately.
