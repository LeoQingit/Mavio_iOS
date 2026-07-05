# Final Review Phase 8: Final Cross-Repo Verification

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Refresh final cross-repo pins after code/doc commits and run the end-to-end verification plus multi-agent review.

## Acceptance criteria

- [ ] iOS `.github/network-ci/android-ref.txt` matches the final Android commit if Android changed.
- [ ] Android `.github/network-ci/ios-ref.txt` matches the final iOS commit if iOS changed.
- [ ] iOS validators and network package tests pass or any environment-only blocker is documented with evidence.
- [ ] Android validators and network/app-networking checks pass.
- [ ] Multi-agent review finds no unresolved Critical or Important runtime/parity/CI/security issues in scope.
- [ ] Worktrees are clean except for intentional unpushed branch state.

## Blocked by

None.
