## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: ready
Label: ready-for-afk

Make standalone `mavio-network` fail closed in strict CI/release mode when `mavio-real-backend-test-support` is missing, while preserving local non-strict developer convenience.

## Acceptance criteria

- [ ] `MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1` fails configuration if standalone `mavio-network` cannot include the sibling test-support module.
- [ ] Non-strict local standalone checkout keeps the existing warning/exclude behavior.
- [ ] Android CI validator proves the strict-mode gate exists and executes or source-checks the fail-closed path.
- [ ] Android focused tests and validator pass.

## Blocked by

- `2026-07-06-round4-phase-1-real-backend-secret-log-hardening.md`
