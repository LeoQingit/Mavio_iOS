# Bound iOS backend summary scanner work per scalar

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 3

## What to build

Track captured JSON-string scalar count incrementally so backend summary scanning performs constant-time limit checking per input scalar while preserving current streaming, escape, field-cap, and summary semantics.

## Acceptance criteria

- [ ] Long captured keys, code values, and message values retain the 4,096-scalar cap.
- [ ] Fragmented UTF-8 and escaped strings decode exactly as before.
- [ ] The scalar hot path does not recompute the captured buffer's scalar count.
- [ ] The existing 1 MiB scan budget and delegate ordering remain unchanged.
- [ ] Focused backend-error tests pass.

## Blocked by

None - can start immediately.

