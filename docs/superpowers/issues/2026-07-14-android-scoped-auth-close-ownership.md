# Preserve sibling scopes when closing Android auth sessions

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 4

## What to build

Give every Android coordinated auth session explicit coordinator ownership. A borrowed scoped session closes and drains only its own scope; an owned session retains the existing coordinator-wide shutdown behavior.

## Acceptance criteria

- [ ] Closing one borrowed session through `close()` leaves a sibling scope able to refresh.
- [ ] Closing one borrowed session through `closeAndDrain()` waits for only that scope and leaves siblings usable.
- [ ] Public-constructor sessions continue to close their owned coordinator globally.
- [ ] Scope and coordinator close paths remain idempotent and preserve fatal cleanup reporting.
- [ ] Focused coordinator tests pass.

## Blocked by

None - can start immediately.

