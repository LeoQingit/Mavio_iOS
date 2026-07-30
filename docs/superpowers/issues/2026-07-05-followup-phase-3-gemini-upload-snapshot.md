Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Superseded by later runtime-review decisions: Gemini direct `upload, finalize` file uploads must keep transient transport retry disabled because the endpoint sequence is not replay-safe. File-backed overloads remain preferred for large payload memory behavior, but they do not opt into upload replay snapshots.

## Acceptance criteria

- [x] iOS file-path Gemini direct upload endpoint remains `.automatic` with transient transport retry disabled.
- [x] Android file-path Gemini direct upload endpoint remains `EndpointReplayPolicy.Automatic` with transient transport retry disabled.
- [x] iOS and Android byte-array/data Gemini upload overloads remain automatic.
- [x] Focused iOS `NetworkWiringTests` and Android `GeminiUploadRequestsTest` pass.

## Completion notes

- Earlier notes in this issue incorrectly described direct file upload as replay-safe. Later review and implementation converged on disabled transient retry for Gemini direct `upload, finalize`.
- Current guards live in iOS `NetworkWiringTests` and Android `GeminiUploadRequestsTest`.

## Blocked by

None - can start immediately.
