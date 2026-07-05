# Round 3 Phase 2: Auth Cleanup Generation Guard

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-3-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-3.md`

## What to build

Prevent refresh commits that were staged before auth cleanup from writing a stale token after cleanup has cleared session state, on both iOS and Android app auth coordinators.

## Acceptance criteria

- [ ] iOS cleanup increments an internal refresh generation and makes previously staged refresh commits stale.
- [ ] Android cleanup increments the same conceptual generation and makes previously staged refresh commits stale.
- [ ] Existing successful refresh commit paths remain green.
- [ ] Focused iOS and Android auth coordinator tests pass.
- [ ] No public API changes.

## Blocked by

None - can start immediately.
