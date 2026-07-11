# Terminal Progress Result Arbitration

Status: ready-for-agent
Type: AFK

## What to build

Give terminal progress and final result delivery one success/cancellation linearization point on iOS and Android.

## Acceptance criteria

- [ ] Cancellation or epoch retirement that wins before result commit emits no `1.0`.
- [ ] Success that wins first emits exactly one `1.0` after decode and final fences.
- [ ] A terminal observer cannot retroactively turn an already committed success into cancellation.
- [ ] Intermediate progress remains monotonic and strictly below `1.0`.
- [ ] Shared behavior tests pass on both platforms.

## Blocked by

- `2026-07-11-runtime-audit-epoch-provenance.md`
