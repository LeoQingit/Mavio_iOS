## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: ready
Label: ready-for-afk

Align iOS app factory session ownership with the existing core `NetworkClientSessionOwnership` contract so app-created sessions are invalidated on client close and injected sessions remain borrowed.

## Acceptance criteria

- [ ] App factory clients created without a supplied `ManagedURLSession` invalidate their app-created session on `close()`.
- [ ] App factory clients created with a supplied `ManagedURLSession` do not invalidate the borrowed session on `close()`.
- [ ] Refresh clients created inside app dependencies use matching ownership semantics.
- [ ] Focused app wiring and core network tests pass.

## Blocked by

- `2026-07-06-round4-phase-1-real-backend-secret-log-hardening.md`
