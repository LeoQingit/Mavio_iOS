# Round 3 Phase 3: Android Test Quality Hardening

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-3-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-3.md`

## What to build

Convert Android upload replay guard coverage from source-shape auditing to behavior testing, and make close/drain race tests fail deterministically instead of relying on unbounded waits.

## Acceptance criteria

- [ ] Non-replay upload-file behavior test proves transport receives the caller's original file path.
- [ ] Close/drain race tests use bounded waits for future/drain completion.
- [ ] Focused Android network and app-networking tests pass.
- [ ] No production runtime behavior changes are introduced by this phase.

## Blocked by

None - can start immediately.
