## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: ready
Label: ready-for-afk

Make Android Gemini forwarded init opt in to replay-safe refresh retry so a stale-token 401 can force-refresh and replay the deterministic JSON init request.

## Acceptance criteria

- [ ] `GeminiUploadEndpoints.forwardedInit(...)` returns `EndpointReplayPolicy.ReplaySafe`.
- [ ] A failing-then-passing Android app-networking test covers the endpoint replay policy.
- [ ] Android app-networking tests pass.

## Blocked by

None - can start immediately.
