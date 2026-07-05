Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Harden CI and coverage signal for network release gates without requiring unavailable real-backend secrets or devices on PR/push.

## Acceptance criteria

- [ ] Android `mavio-app-networking` has a coverage gate or explicit validator-backed threshold decision.
- [ ] iOS `network-unit` platform jobs depend on the CI config gate or expose an aggregate check that cannot be misconfigured away.
- [ ] Real-backend automatic PR/push execution remains a documented governance decision, not an accidental omission.
- [ ] iOS and Android CI validators pass.
- [ ] Local Gradle coverage/test commands pass.

## Blocked by

None - can start after release-gate semantics are updated.
