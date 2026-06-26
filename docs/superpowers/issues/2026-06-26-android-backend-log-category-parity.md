Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Align Android backend failure log categories with iOS by changing backend failures from `backend:<code>` to `backend_status:<code>`.

## Acceptance criteria

- [ ] `NetworkError.Backend` failures log category `backend_status:<code>`.
- [ ] Diagnostic summaries remain unchanged and do not leak backend body content.
- [ ] Android logging and pipeline tests cover the category rename.

## Blocked by

None - can start immediately.
