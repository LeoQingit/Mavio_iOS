# Network TLS Pinning HITL Decision

Status: blocked-needs-human-api-decision
Label: ready-for-human

## What to decide

Provide official production SPKI pins, backup pins, rotation and rollback policy, and platform failure behavior before production TLS pinning is enabled.

## Acceptance criteria

- [ ] Current and backup SPKI pins are supplied by the backend/security owner.
- [ ] Rotation and rollback procedure is documented.
- [ ] iOS and Android debug/test transports can opt out safely.
- [ ] Production hosts enforce pins only after the above are approved.
- [ ] iOS and Android pinning behavior is covered by shared contract docs and platform tests.

## Blocked by

Human security/API decision.
