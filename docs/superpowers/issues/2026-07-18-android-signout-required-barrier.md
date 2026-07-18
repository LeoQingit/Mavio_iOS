# Android Sign-Out Required Barrier

Status: ready-for-agent

Severity: P2

Spec: `docs/superpowers/specs/2026-07-18-project-audit-p2-remediation-design.md`

Plan: `docs/superpowers/plans/2026-07-18-project-audit-p2-remediation.md`

## Problem

The pre-response sign-out retirement sentinel uses a one-second server delay
and is absent from the exact required-test registry. A future ordering
regression can therefore obtain a false-green local gate.

## Required Outcome

- Replace the delay with the existing request-arrived/release-response barrier.
- Assert local retirement while the response remains blocked.
- Add the exact test identity to the app-networking required registry.
- Update Android-local inventory smoke coverage.
- Do not use sleeps, duration increases, or negative timeouts.

