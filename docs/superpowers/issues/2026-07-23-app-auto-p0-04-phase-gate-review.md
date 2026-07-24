# Independently review the whole-App unit baseline

Status: deferred-non-blocking
Labels: test-automation, ios, review, test-trust
Priority: P0
Phase: P0
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-01-reconcile-plan-and-inventory.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-02-canonical-local-unit-gate.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`

## Goal

Prove independently that P0 executes all planned deterministic tests and fails safely.

## Scope

- Run the unit and coverage gates from a clean derived-data/result location.
- Compare discovered and executed tests and record actual counts, skips, and duration.
- Poison zero-test, missing-result, failed-suite, and malformed-evidence inputs.
- Review the full P0 diff for spec compliance and test trust.

## Verification

Use the commands in the three prerequisite tickets and retain their logs/results.

## Acceptance criteria

- Every planned target executes and all expected results are accounted for.
- Every poison probe fails for the intended reason.
- No unresolved P0-P3 review finding remains.
- The ticket records whether P1 may start.

## Review focus

This is a review-only ticket; do not expand production or test infrastructure scope.

## Frozen handoff

The user froze further adversarial P0 work on 2026-07-23 and explicitly authorized
P1 simulator UI automation to start from the practical P0 checkpoint. The remaining
clean-checkout and remote branch-protection checks are deferred to the commit/CI
handoff and do not block P1.
