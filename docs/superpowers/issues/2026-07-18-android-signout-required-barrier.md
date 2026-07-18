# Android Sign-Out Required Barrier

Status: completed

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

## Resolution

Implemented in Android root commit
`7c3611b9b5a88613c3de8031eb34d4a99543c78f`.

The new smoke sentinel failed against the delay-based test. The barrier-driven
test, exact required identity, required app-networking gate, direct regression,
and `AppNetworkingGradleSmokeTest` all passed after the change. Independent
task review approved the implementation; the main thread reran the required
and smoke gates successfully.
