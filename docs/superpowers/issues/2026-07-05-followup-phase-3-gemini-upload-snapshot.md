Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Make Gemini direct file uploads on iOS and Android opt into the existing replay-safe upload-file snapshot mechanism, while keeping byte-array upload overloads automatic.

## Acceptance criteria

- [x] iOS file-path Gemini direct upload endpoint has `.replaySafe`.
- [x] Android file-path Gemini direct upload endpoint has `EndpointReplayPolicy.ReplaySafe`.
- [x] iOS and Android byte-array/data Gemini upload overloads remain automatic.
- [x] Focused iOS `NetworkWiringTests` and Android `GeminiUploadRequestsTest` pass.

## Completion notes

- iOS commit: `7ee2456` `fix: make ios gemini file upload replay safe`.
- Android commit: `a57c6da` `fix: make android gemini file upload replay safe`.
- Verified with focused xcodebuild and Gradle test invocations, plus two read-only subagent reviews for spec compliance and code quality.

## Blocked by

None - can start immediately.
