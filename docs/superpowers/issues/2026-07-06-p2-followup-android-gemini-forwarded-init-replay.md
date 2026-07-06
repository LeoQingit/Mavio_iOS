## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: complete
Label: complete

Make Android Gemini forwarded init opt in to replay-safe refresh retry so a stale-token 401 can force-refresh and replay the deterministic JSON init request.

## Acceptance criteria

- [x] `GeminiUploadEndpoints.forwardedInit(...)` returns `EndpointReplayPolicy.ReplaySafe`.
- [x] A failing-then-passing Android app-networking test covers the endpoint replay policy.
- [x] Android app-networking tests pass.

## Completion notes

- Android commits: `f713c2f9173d0e9ef652e8c8813279f905cebcc8`, `e2fac94da2d47c928201f27bc06ec4db3c4c089b`, `67dccb6b36f6a9608219579712b3f049a2f14fa9`.
- `GeminiUploadRequestsTest` now locks forwarded init as `ReplaySafe` with disabled transport retry, and direct init as `Automatic`.
- Targeted `GeminiUploadRequestsTest` passed.

## Blocked by

None - can start immediately.
