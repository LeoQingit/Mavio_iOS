## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: complete
Label: complete

Reconcile stale review docs and issue tracker entries so current operator guidance matches code reality.

## Acceptance criteria

- [x] The stale real-backend `base_url` dispatch-input issue is marked fixed or superseded.
- [x] The network-review README links all current HITL release-gate/setup issues or explicitly marks superseded routes.
- [x] TLS pinning has one canonical HITL issue.
- [x] GitHub workflow command notes no longer claim this checkout has no remote.
- [x] Targeted stale scans pass.

## Completion notes

- iOS commit: `c1db05a86a64943200363f1ede41704337e438b3`.
- `2026-07-04-real-backend-base-url-secret-exfiltration.md` is complete and points to the closing implementation.
- `2026-07-06-hitl-production-certificate-pinning-policy.md` is the canonical TLS pinning HITL issue.

## Blocked by

None - can start immediately.
