# End-To-End Deadline And Replay Snapshot Cleanup

Status: complete
Type: AFK

## What to build

Make request budgets cover all pre-transport work, close snapshot resource leaks, avoid unnecessary Android upload snapshots, and make iOS finite-timeout conversion non-trapping.

## Acceptance criteria

- [x] iOS cancellation after budget reservation releases the reservation.
- [x] iOS snapshot and proactive-refresh elapsed time reduce the first transport budget.
- [x] Exhausted iOS budget prevents transport and returns timeout.
- [x] Android creates upload snapshots only when transport/status or 401 replay is reachable.
- [x] Huge finite iOS timeout values saturate without trapping.

## Blocked by

- `2026-07-11-runtime-audit-terminal-progress.md`
