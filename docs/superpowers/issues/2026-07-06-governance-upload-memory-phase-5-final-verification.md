## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: ready-for-agent
Label: review

Refresh cross-repo pins after substantive commits, run final gates, dispatch read-only review agents, and record final verification evidence.

## Acceptance criteria

- [ ] iOS `.github/network-ci/android-ref.txt` points at the latest substantive Android commit.
- [ ] Android `.github/network-ci/ios-ref.txt` points at the latest substantive iOS commit.
- [ ] iOS validator and NetworkWiringTests pass.
- [ ] Android `mavio-network` and `mavio-app-networking` tests pass.
- [ ] Android network CI validator passes.
- [ ] Read-only review reports no unresolved P0/P1/P2 in the implemented scope.
- [ ] Final verification notes include commit SHAs, pin targets, gate output, and review summaries.

## Blocked by

- `2026-07-06-governance-upload-memory-phase-1-docs-validator.md`
- `2026-07-06-governance-upload-memory-phase-4-gemini-memory-backed-docs.md`
