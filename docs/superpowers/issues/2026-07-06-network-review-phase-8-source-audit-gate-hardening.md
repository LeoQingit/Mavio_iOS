Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Replace or narrow brittle source-string audit gates where behavior tests can guard the same invariant.

## Acceptance criteria

- [x] Runtime invariants are covered by behavior tests rather than dead-code/comment-sensitive source scans where practical.
- [x] CI workflow/source validation remains only for configuration invariants.
- [x] Affected validators and tests pass.

## Blocked by

- Runtime fix phases that provide the behavior coverage being substituted.

## Completion notes

- Android network module: `9318c44 test: remove brittle network source audits`
- Android root pointer: `3b4f1a0 chore: update network module for source audit cleanup`
- Removed production source-string scans for `EndpointPipeline` helper shape and `TokenRefreshCoordinator.close()` implementation shape.
- Kept configuration/API/documentation source gates where behavior tests cannot express the invariant cleanly.
- Verified affected `NetworkPipelineTest` and `TokenRefreshCoordinatorTest` behavior coverage.
