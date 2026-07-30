# Preserve sibling scopes when closing Android auth sessions

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 4

## What to build

Give every Android coordinated auth session explicit coordinator ownership. A borrowed scoped session closes and drains only its own scope; an owned session retains the existing coordinator-wide shutdown behavior.

## Acceptance criteria

- [x] Closing one borrowed session through `close()` leaves a sibling scope able to refresh.
- [x] Closing one borrowed session through `closeAndDrain()` waits for only that scope and leaves siblings usable.
- [x] Public-constructor sessions continue to close their owned coordinator globally.
- [x] Scope and coordinator close paths remain idempotent and preserve fatal cleanup reporting.
- [x] Focused coordinator tests pass.

## Blocked by

None.

## Resolution

Borrowed auth sessions close and drain only their owned scope, while public-constructor sessions retain global coordinator ownership (`e248a3b..d8a64f1`).

## Verification

Focused sibling-scope, global-owner, idempotence, and fatal-reporting regressions passed; the coordinator class passed `80/80`. Independent review was clean.
