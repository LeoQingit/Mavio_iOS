# Prevent escaped tasks from reusing a finished iOS request lease

Status: complete

## What to build

Allow a task spawned from a public callback to acquire a fresh request lease after the inherited parent lease has finished, while retaining active nested-request reuse.

## Acceptance criteria

- [x] An escaped task inheriting a finished lease reacquires lifecycle registration.
- [x] A genuinely active nested request still reuses its parent lease.
- [x] Close and session-epoch cancellation still prevent stale requests from delivering results.

## Blocked by

None - can start immediately.
