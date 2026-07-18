# Fence Android refresh success after waiter cleanup

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 5

## What to build

Recheck caller cancellation after non-cancellable refresh waiter and map cleanup, before publishing a successful refresh context. Cleanup remains durable and an already committed refresh result is not rolled back.

## Acceptance criteria

- [x] Cancellation while successful waiter cleanup is blocked returns native cancellation.
- [x] Code immediately following the public refresh call is not reached by the canceled caller.
- [x] The completed refresh commit remains exactly once and is not discarded.
- [x] Existing cancellation-before-commit and cancellation-after-commit semantics remain unchanged.
- [x] Focused coordinator tests pass.

## Blocked by

Resolved dependency: `docs/superpowers/issues/2026-07-14-android-scoped-auth-close-ownership.md`.

## Resolution

Successful refresh now performs a final ambient-cancellation fence after waiter cleanup without rolling back an already completed commit (`d8a64f1..00a9b27`).

## Verification

The blocked-cleanup cancellation RED/GREEN regression and neighboring commit/cancellation controls passed; the coordinator class passed `81/81`. Independent review was clean.
