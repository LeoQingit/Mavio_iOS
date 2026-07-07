Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Add an in-flight disk budget for replay-safe upload file snapshots on iOS and Android while preserving replay-safe upload semantics.

## Acceptance criteria

- [ ] iOS enforces a default 2 GiB process-wide in-flight replay snapshot budget.
- [ ] Android enforces the same default budget and error semantics.
- [ ] Exceeding the budget fails fast with an explicit upload replay snapshot budget error.
- [ ] Snapshot reservations are released on success, failure, cancellation, and cleanup.
- [ ] Non-replay-safe uploads do not reserve snapshot budget.

## Blocked by

None - can start immediately.
