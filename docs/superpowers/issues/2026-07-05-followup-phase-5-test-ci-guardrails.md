Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Strengthen targeted test and CI guardrails for runtime classes, response-body cancellation flake risk, iOS logger behavior, and real-backend workflow policy.

## Acceptance criteria

- [ ] Android critical Jacoco includes cover runtime pipeline, auth coordinator, OkHttp transport, response collector, and upload progress body classes.
- [ ] The Android response-body cancellation test is deterministic or explicitly guarded against flake regressions.
- [ ] iOS logger sanitization has a behavior-level test, not only a source-string guard.
- [ ] Real-backend workflow policy is documented as manual/release gate unless a separate decision approves automatic triggers.
- [ ] Focused iOS and Android tests pass.

## Blocked by

None - can start immediately.
