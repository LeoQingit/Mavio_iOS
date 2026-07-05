# Final Review Phase 6: Android CI YAML Validator Hardening

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Replace fragile text-window CI validator checks with semantic YAML checks that reject comments, disabled steps, and continue-on-error gates.

## Acceptance criteria

- [x] Required Gradle gates must appear in an enabled workflow step.
- [x] Steps with `if: false` or `continue-on-error: true` do not satisfy the validator.
- [x] Comment-only or heredoc-only appearances of required commands do not satisfy the validator.
- [x] Existing Android validator tests cover the false-green cases.

## Completion notes

- Android commit `12187b8` replaces text-window Gradle gate detection with YAML parsing of enabled workflow steps.
- Added validator self-tests for disabled steps, `continue-on-error`, comment-only commands, and heredoc-only commands.
- Android `validate-gradle-dependency-verification.sh`, validator tests, `validate-network-ci-config.sh`, and `git diff --check` passed.

## Blocked by

None.
