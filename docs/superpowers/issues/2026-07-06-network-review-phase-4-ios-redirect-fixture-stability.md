Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Stabilize the iOS shared redirect contract fixture so same-origin redirects deterministically complete at the final response instead of racing with the original 302.

## Acceptance criteria

- [x] `RedirectPolicyContractFixtureTests` passes repeatedly.
- [x] Same-origin single-hop and multi-hop cases end at the fixture's expected 200 response.
- [x] Cross-origin redirect rejection behavior remains covered.

## Completion notes

- Implemented in iOS package commit `2f8eb03`.
- Removed the asynchronous original-302 completion race from the shared redirect fixture.
- Verified with three repeated `RedirectPolicyContractFixtureTests` runs and focused default managed-session redirect tests.

## Blocked by

None - can start immediately.
