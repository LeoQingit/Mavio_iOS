Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Stabilize the iOS shared redirect contract fixture so same-origin redirects deterministically complete at the final response instead of racing with the original 302.

## Acceptance criteria

- [ ] `RedirectPolicyContractFixtureTests` passes repeatedly.
- [ ] Same-origin single-hop and multi-hop cases end at the fixture's expected 200 response.
- [ ] Cross-origin redirect rejection behavior remains covered.

## Blocked by

None - can start immediately.
