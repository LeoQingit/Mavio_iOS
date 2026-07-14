# Make Android required runtime tests an exact mirror

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-android-progress-ownership-and-required-gate-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-android-progress-ownership-and-required-gate.md`
- Evidence: `.superpowers/sdd/validation-android-required-governance.md`

## What to build

Replace the partial required-test smoke list with an exact independent mirror of
the complete `requiredNetworkTests` identity map. Promote the three confirmed
broad-only runtime invariants and the strongest new progress-ownership tests
into the mandatory gate.

## Acceptance criteria

- [ ] Missing, extra, renamed, duplicate, or class-substituted required test identities fail the smoke guard.
- [ ] Both coordinated-auth close/load tests are mandatory.
- [ ] Non-replayable POST mid-body disconnect is mandatory.
- [ ] Strong progress ownership and 401 no-refresh regressions are mandatory.
- [ ] Mutation probes prove each promoted invariant can turn the required gate red.
- [ ] Required and full Android gates pass, followed by independent review.

## Blocked by

Runtime issue `2026-07-14-android-logical-progress-failure-ownership.md` must
finish first so its final test identities can be registered exactly.
