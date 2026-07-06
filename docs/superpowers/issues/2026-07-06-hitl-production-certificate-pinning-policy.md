# HITL Production Certificate Pinning Policy

Status: blocked-needs-human-api-decision
Label: ready-for-human

## What to decide

Provide the production certificate or SPKI pinning policy before either platform enables production pin enforcement.

## Acceptance criteria

- [ ] Backend/security owners provide current and backup pins.
- [ ] Rotation, rollback, and expiry procedures are approved.
- [ ] Failure behavior is specified for iOS and Android.
- [ ] Debug/test opt-out behavior is documented and covered by tests.
- [ ] The decision covers the older, superseded `docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md` scope.

## Blocked by

Human security/API decision.

## Canonical status

This is the canonical production certificate/SPKI pinning HITL issue. The older `docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md` tracker is superseded by this issue.
