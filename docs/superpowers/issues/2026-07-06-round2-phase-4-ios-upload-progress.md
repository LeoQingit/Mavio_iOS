Status: complete
Label: complete

## What to build

Make iOS upload progress match Android semantics across retry/replay attempts and prevent unbounded queued progress callbacks.

## Acceptance criteria

- [x] iOS upload progress never decreases across retry/replay attempts.
- [x] Final `1.0` is emitted once only after successful response decoding.
- [x] Queued non-terminal progress callbacks are coalesced to the latest pending value.
- [x] Existing cancellation and terminal-progress tests still pass.

## Blocked by

None - can start immediately.
