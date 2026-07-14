# Growing Replay-Safe Upload Can Exceed Snapshot Budget

Status: needs-triage

## Decision

Recorded on 2026-07-13 and explicitly deferred from the current implementation batch.

## Finding

On both iOS and Android, replay-safe file snapshot reservation is based on an observed source size. A source that grows while being copied can produce a snapshot larger than the reserved 2 GiB process budget and the nominal per-snapshot bound.

## Future acceptance criteria

- Snapshot bytes written cannot exceed the granted reservation.
- Growth races fail deterministically and remove partial snapshots.
- Reservations are released on every terminal path.
- Both platforms expose equivalent failure semantics.
