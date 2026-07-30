Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-review-p1-remediation.md`

## What to build

Tighten Android `mavio-network` critical branch coverage so low coverage in a single critical runtime class cannot be hidden by aggregate bundle coverage.

## Acceptance criteria

- [ ] The Android coverage gate fails when any listed critical network/auth/session class has zero matched counters.
- [ ] The Android coverage gate fails when any listed critical network/auth/session class is below the agreed branch threshold.
- [ ] Existing `:mavio-network:jacocoTestCoverageVerification` or an adjacent verification task reports the exact class that failed.
- [ ] The guard is covered by a deterministic test or fixture that proves a missing/low critical class cannot pass silently.

## Blocked by

None - can start immediately.
