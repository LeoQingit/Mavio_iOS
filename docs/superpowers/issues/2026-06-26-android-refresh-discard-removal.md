Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Remove Android's refresh discard API and behavior so auth refresh staging semantics match iOS. The Android network package should no longer expose or call `discardRefreshedSession`, and Android app glue should stop wiring or testing that callback.

## Acceptance criteria

- [ ] Android network auth interfaces no longer expose `discardRefreshedSession`.
- [ ] `TokenRefreshCoordinator` cancellation after load but before commit no longer calls a discard hook.
- [ ] Android app glue no longer wires or implements refresh discard.
- [ ] Existing cancellation and commit invariants remain covered by tests.
- [ ] Android root records the updated `mavio-network` submodule pointer after the submodule commit.

## Blocked by

None - can start immediately.
