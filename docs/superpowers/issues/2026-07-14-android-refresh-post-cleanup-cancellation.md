# Fence Android refresh success after waiter cleanup

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 5

## What to build

Recheck caller cancellation after non-cancellable refresh waiter and map cleanup, before publishing a successful refresh context. Cleanup remains durable and an already committed refresh result is not rolled back.

## Acceptance criteria

- [ ] Cancellation while successful waiter cleanup is blocked returns native cancellation.
- [ ] Code immediately following the public refresh call is not reached by the canceled caller.
- [ ] The completed refresh commit remains exactly once and is not discarded.
- [ ] Existing cancellation-before-commit and cancellation-after-commit semantics remain unchanged.
- [ ] Focused coordinator tests pass.

## Blocked by

- `docs/superpowers/issues/2026-07-14-android-scoped-auth-close-ownership.md`

