# Android Refresh Failure Ownership

Status: ready-for-agent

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

