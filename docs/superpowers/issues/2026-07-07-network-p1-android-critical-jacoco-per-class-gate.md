Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Tighten Android critical coverage enforcement so low coverage in a single critical network/auth/session class cannot be hidden by bundle-level aggregate coverage.

## Acceptance criteria

- [ ] The `mavio-network` coverage gate no longer uses bundle aggregation for critical line and branch rules.
- [ ] The gate fails when a listed critical class is missing or below the configured threshold.
- [ ] The failure identifies the class or exact XML verification target that failed.
- [ ] A deterministic smoke test or negative probe proves bundle aggregation cannot silently pass.

## Blocked by

None - can start immediately.
