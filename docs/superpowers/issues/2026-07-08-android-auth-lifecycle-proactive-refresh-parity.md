Status: complete

## What to build

Make Android auth close/drain and proactive refresh failure semantics explicit and aligned with iOS where user-visible behavior overlaps.

## Acceptance criteria

- [x] `close()` does not leak uncaught background coroutine exceptions from drain cleanup.
- [x] `closeAndDrain()` surfaces cleanup failures according to the documented rule.
- [x] Proactive refresh failure without fallback token preserves the original refresh failure and does not rewrite it to `InvalidRequest`.
- [x] Notification semantics for proactive refresh failure match iOS for equivalent failures.

## Blocked by

None - can start immediately.
