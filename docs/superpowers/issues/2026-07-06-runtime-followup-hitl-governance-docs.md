## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Status: complete

Update review indexes and local issues so HITL release gates, production certificate/SPKI pinning, real-backend logging metadata risk, and upload-memory semantics are tracked accurately.

## Acceptance criteria

- [x] Required GitHub checks are listed as open HITL/admin work, not source-level enforcement.
- [x] Production certificate/SPKI pinning is listed as disabled and blocked on human security/API decision.
- [x] Real-backend log metadata exposure tracker is resolved after parent runner parse-then-redact hardening.
- [x] Gemini memory-backed upload docs and file-backed replay snapshot caveats are current.

## Completion notes

- `docs/network-review/README.md` now separates open HITL backlog items from resolved governance/security-log hardening items.
- Upload data payload policy wording now matches the accepted no-framework-hard-cap decision.
- Parent cleanup journal is marked superseded/complete and the metadata policy tracker is complete: `docs/superpowers/issues/2026-07-06-runtime-followup-real-backend-log-metadata-policy.md`.

## Blocked by

Human repository-admin and security/API decisions remain for actual GitHub enforcement and production pin configuration. Real-backend metadata policy is source-complete in this batch.
