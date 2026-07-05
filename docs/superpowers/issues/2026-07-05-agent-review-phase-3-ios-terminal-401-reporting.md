Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Make iOS report terminal refresh failure after a replayed 401 even when the shared retry budget has been consumed.

## Acceptance criteria

- [ ] iOS test covers `503 retry -> 401 -> force refresh -> replayed terminal 401`.
- [ ] Terminal refresh failure is reported exactly once.
- [ ] iOS replay budget still prevents starting an additional replay attempt.
- [ ] Focused SwiftPM pipeline tests pass.
- [ ] Spec/parity and code-quality reviewers approve.

## Blocked by

None - can start immediately.
