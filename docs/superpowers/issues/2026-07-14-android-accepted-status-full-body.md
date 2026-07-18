# Preserve accepted HTTP response bodies on Android

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 7

## What to build

Treat every endpoint-accepted Android HTTP status as successful output for response-body collection. Retryable or refresh-related status numbers must not force an accepted response through bounded diagnostic retention.

## Acceptance criteria

- [x] An accepted 503 carrying 300 KiB returns all bytes under the endpoint's normal limit.
- [x] JSON whose closing syntax lies after 256 KiB decodes successfully when 503 is accepted.
- [x] The accepted response performs one transport attempt and triggers no auth refresh or terminal invalidation.
- [x] Unacceptable 401, 429, and 503 responses preserve existing diagnostic and retry behavior.
- [x] Focused real-transport tests pass.

## Blocked by

Resolved dependency: `docs/superpowers/issues/2026-07-14-android-mid-body-disconnect-retry.md`.

## Resolution

Accepted Android responses now collect under the endpoint's normal response-body limit while rejected statuses retain bounded diagnostics (`bf512ab..ef7770d`).

## Verification

The 300 KiB and late-closing JSON regressions plus rejected-status retry/auth controls passed with the full `NetworkPipelineTest`. Independent review was clean.
