# Recompute Android transport timeout after preparation

Status: complete

## What to build

Derive the Android per-call transport timeout from the budget remaining after request preparation completes.

## Acceptance criteria

- [x] Preparation time is deducted before the transport timeout is installed.
- [x] An exhausted budget prevents transport from starting.
- [x] Existing retry and upload timeout profiles remain bounded and unchanged otherwise.

## Blocked by

None - can start immediately.
