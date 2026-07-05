Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Make Gemini direct file uploads on iOS and Android opt into the existing replay-safe upload-file snapshot mechanism, while keeping byte-array upload overloads automatic.

## Acceptance criteria

- [ ] iOS file-path Gemini direct upload endpoint has `.replaySafe`.
- [ ] Android file-path Gemini direct upload endpoint has `EndpointReplayPolicy.ReplaySafe`.
- [ ] iOS and Android byte-array/data Gemini upload overloads remain automatic.
- [ ] Focused iOS `NetworkWiringTests` and Android `GeminiUploadRequestsTest` pass.

## Blocked by

None - can start immediately.
