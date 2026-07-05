# Final Review Phase 6: Android CI YAML Validator Hardening

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Replace fragile text-window CI validator checks with semantic YAML checks that reject comments, disabled steps, and continue-on-error gates.

## Acceptance criteria

- [ ] Required Gradle gates must appear in an enabled workflow step.
- [ ] Steps with `if: false` or `continue-on-error: true` do not satisfy the validator.
- [ ] Comment-only or heredoc-only appearances of required commands do not satisfy the validator.
- [ ] Existing Android validator tests cover the false-green cases.

## Blocked by

None.
