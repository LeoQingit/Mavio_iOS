# Round 2 Phase 4: Retry Budget and Drain Race

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-2-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-2.md`

## What to build

Close Android runtime edge cases found in review: 401 replay must not reset the logical retry budget, and app auth `closeAndDrain()` must not invalidate a refresh commit that has already entered the commit path.

## Acceptance criteria

- [ ] Android retry tests prove 401 replay shares the logical retry budget with HTTP-status and transport retry.
- [ ] Android implementation carries that budget across recursive pipeline calls.
- [ ] Android app auth tests cover close/drain racing with an already-started refresh commit.
- [ ] Focused Android network and app-networking tests pass.

## Blocked by

None - can start immediately.
