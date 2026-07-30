# Bound iOS backend summary scanner work per scalar

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 3

## What to build

Track captured JSON-string scalar count incrementally so backend summary scanning performs constant-time limit checking per input scalar while preserving current streaming, escape, field-cap, and summary semantics.

## Acceptance criteria

- [x] Long captured keys, code values, and message values retain the 4,096-scalar cap.
- [x] Fragmented UTF-8 and escaped strings decode exactly as before.
- [x] The scalar hot path does not recompute the captured buffer's scalar count.
- [x] The existing 1 MiB scan budget and delegate ordering remain unchanged.
- [x] Focused backend-error tests pass.

## Blocked by

None.

## Resolution

The backend summary scanner now tracks captured scalar length incrementally while preserving the 4,096-scalar value cap and 1 MiB scan budget (`26c27e8..1ac8b54`).

## Verification

Discriminating fragmented UTF-8, escape, long-value, and work-bound regressions passed; `NetworkErrorBackendTests` passed `35/35`. Independent review was clean.
