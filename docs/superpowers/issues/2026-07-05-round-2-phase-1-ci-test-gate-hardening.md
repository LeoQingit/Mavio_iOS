# Round 2 Phase 1: CI/Test Gate Hardening

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-2-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-2.md`

## What to build

Make iOS and Android network CI validators fail closed for the review findings: iOS real-backend secret configuration tests must be included in the normal unit gate, iOS gate-bearing workflow steps must not be conditional or non-blocking, and Android Gradle gate validation must reject masked Gradle failures such as `|| true`.

## Acceptance criteria

- [ ] iOS network unit runner includes `MavioTests/RealBackendConfigurationTests`.
- [ ] iOS CI validator rejects disabled or `continue-on-error` gate-bearing run steps.
- [ ] Android Gradle validator rejects `|| true`, trailing `; true`, and conditional Gradle gate steps.
- [ ] Validator self-tests cover the new bypass cases.
- [ ] Focused validation commands pass.

## Blocked by

None - can start immediately.
