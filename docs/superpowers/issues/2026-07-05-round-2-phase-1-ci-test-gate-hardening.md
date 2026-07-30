# Round 2 Phase 1: CI/Test Gate Hardening

Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-2-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-2.md`

## What to build

Make iOS and Android network CI validators fail closed for the review findings: iOS real-backend secret configuration tests must be included in the normal unit gate, iOS gate-bearing workflow steps must not be conditional or non-blocking, and Android Gradle gate validation must reject masked Gradle failures such as `|| true`.

## Acceptance criteria

- [x] iOS network unit runner includes `MavioTests/RealBackendConfigurationTests`.
- [x] iOS CI validator rejects disabled or `continue-on-error` gate-bearing run steps.
- [x] Android Gradle validator rejects `|| true`, trailing `; true`, and conditional Gradle gate steps.
- [x] Validator self-tests cover the new bypass cases.
- [x] Focused validation commands pass.

## Blocked by

None - can start immediately.
