# Preserve accepted HTTP response bodies on Android

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 7

## What to build

Treat every endpoint-accepted Android HTTP status as successful output for response-body collection. Retryable or refresh-related status numbers must not force an accepted response through bounded diagnostic retention.

## Acceptance criteria

- [ ] An accepted 503 carrying 300 KiB returns all bytes under the endpoint's normal limit.
- [ ] JSON whose closing syntax lies after 256 KiB decodes successfully when 503 is accepted.
- [ ] The accepted response performs one transport attempt and triggers no auth refresh or terminal invalidation.
- [ ] Unacceptable 401, 429, and 503 responses preserve existing diagnostic and retry behavior.
- [ ] Focused real-transport tests pass.

## Blocked by

- `docs/superpowers/issues/2026-07-14-android-mid-body-disconnect-retry.md`

