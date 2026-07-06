Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Move Android response body collection off OkHttp callback threads while preserving cancellation and response/body close behavior.

## Acceptance criteria

- [ ] A focused OkHttp transport test proves body collection is dispatched off the callback thread.
- [ ] Response and body close behavior remains covered.
- [ ] Cancellation during collection still cancels the call and resumes exactly once.

## Blocked by

None - can start immediately.
