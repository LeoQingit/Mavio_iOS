# Final Review Phase 7: Contract Docs and TLS Pinning HITL

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Update contract documentation for the runtime semantics changed in this remediation and create a blocking human decision issue for production TLS pinning.

## Acceptance criteria

- [ ] Contract docs state replay-safe upload-file retries use immutable snapshots.
- [ ] Android `closeAndDrain()` is documented as an Android-only lifecycle API.
- [ ] Advanced auth coordinator API asymmetry is documented or removed by implementation.
- [ ] TLS pinning remains disabled until official SPKI pins, backup pins, rotation, rollback, and failure behavior are approved.
- [ ] A dedicated TLS pinning HITL issue exists with `blocked-needs-human-api-decision` status.

## Blocked by

None.
