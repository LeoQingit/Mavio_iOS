# Preserve accepted HTTP response bodies on iOS

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 2

## What to build

Treat every endpoint-accepted HTTP status as successful output for response-body collection. Retryable or refresh-related status numbers must not force an accepted response through bounded diagnostic retention.

## Acceptance criteria

- [x] An accepted 503 carrying 300 KiB returns all bytes under the endpoint's normal limit.
- [x] JSON whose closing syntax lies after 256 KiB decodes successfully when 503 is accepted.
- [x] The accepted response performs one transport attempt and triggers no auth refresh or terminal invalidation.
- [x] Unacceptable 401, 429, and 503 responses preserve existing diagnostic and retry behavior.
- [x] Focused managed-session tests pass.

## Blocked by

None.

## Resolution

Accepted responses now use the endpoint's normal response-body limit instead of the diagnostic error-body cap (`be34c4a..26c27e8`).

## Verification

The discriminating 300 KiB and late-closing JSON regressions passed; `NetworkPipelineTests` passed `270/270`, with retry and auth controls unchanged. Independent review was clean.
