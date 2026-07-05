Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Prevent Android retry handling from sleeping when the retry delay consumes the remaining logical request budget and no retry attempt can start.

## Acceptance criteria

- [ ] A failing Android test proves HTTP status retry does not currently fail fast when `Retry-After` equals the remaining budget.
- [ ] `EndpointPipeline` checks retry delay against remaining logical budget before sleeping.
- [ ] Existing retry behavior still passes for delays within budget.
- [ ] Focused Android retry tests pass.

## Blocked by

None - can start immediately.
