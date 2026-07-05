# Final Review Phase 7: Contract Docs and TLS Pinning HITL

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Update contract documentation for the runtime semantics changed in this remediation and create a blocking human decision issue for production TLS pinning.

## Acceptance criteria

- [x] Contract docs state replay-safe upload-file retries use immutable snapshots.
- [x] Android `closeAndDrain()` is documented as an Android-only lifecycle API.
- [x] Advanced auth coordinator API asymmetry is documented or removed by implementation.
- [x] TLS pinning remains disabled until official SPKI pins, backup pins, rotation, rollback, and failure behavior are approved.
- [x] A dedicated TLS pinning HITL issue exists with `blocked-needs-human-api-decision` status.

## Completion notes

- Android commit `3d73967` documents replay-safe upload snapshots, `MavioAPIClient.commitAuthSession(...)`, Android-only `closeAndDrain()`, and borrowed custom auth-session semantics.
- Created `2026-07-05-network-tls-pinning-hitl-decision.md` as the explicit blocked human/security decision item for production TLS pinning.

## Blocked by

None.
