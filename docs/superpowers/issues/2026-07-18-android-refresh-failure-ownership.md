# Android Refresh Failure Ownership

Status: completed

Severity: P2

Spec: `docs/superpowers/specs/2026-07-18-project-audit-p2-remediation-design.md`

Plan: `docs/superpowers/plans/2026-07-18-project-audit-p2-remediation.md`

## Problem

Borrowed scoped drain can complete after a waiter claims a fatal refresh
failure but before that failure is published. Direct public refresh also
rethrows a top-level cancellation before checking whether it contains a JVM
fatal error.

## Required Outcome

- Pending settlement and fatal ownership are tracked by refresh scope and
  flight identifier.
- Scoped drain waits and consumes only its own failure records.
- Global drain consumes all remaining records without double reporting.
- Fatal errors nested in cancellation win by exact identity.
- Plain cancellation behavior remains unchanged.
- Deterministic barrier tests prove both fixes before implementation.

## Resolution

Implemented in nested Android commit
`6bf3a083cc462f5f5e314b5303c210e71d08f992`, integrated by parent commit
`163c0094d784ca62e5fc7db8ea3a96fa0aed1c2c`.

The scoped publication regression and nested-fatal cause/suppressed matrix
failed before the fix. Focused tests, all 116 `TokenRefreshCoordinatorTest`
cases, and the complete nested `./gradlew test --rerun-tasks` gate passed
afterward. Independent task review reported no findings.
