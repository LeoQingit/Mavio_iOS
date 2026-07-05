Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Reduce brittle source-string test guardrails and timing flake risk in the network tests while retaining behavior coverage.

## Acceptance criteria

- [ ] iOS raw async-bytes cancellation guard is behavior-based if feasible, or explicitly documented as the narrow fallback invariant.
- [ ] Android retry budget source audit is replaced or reduced when behavior tests cover the invariant.
- [ ] Android response-body cancellation test no longer depends on a brittle source audit of another test body.
- [ ] Logger source-string assertions are removed or retained only where no observable behavior seam exists.
- [ ] Focused iOS and Android network tests pass.
- [ ] Test-quality reviewer approves.

## Blocked by

- `2026-07-05-agent-review-phase-5-security-and-cancellation-mediums.md`
