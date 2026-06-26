Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Align Android backend failure log categories with iOS by changing backend failures from `backend:<code>` to `backend_status:<code>`.

## Acceptance criteria

- [x] `NetworkError.Backend` failures log category `backend_status:<code>`.
- [x] Diagnostic summaries remain unchanged and do not leak backend body content.
- [x] Android logging and pipeline tests cover the category rename.

## Completion notes

Implemented and reviewed during the network runtime parity follow-up. Focused tests passed for this slice.

## Blocked by

None - can start immediately.
