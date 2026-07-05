Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Make iOS report terminal refresh failure after a replayed 401 even when the shared retry budget has been consumed.

## Acceptance criteria

- [x] iOS test covers `503 retry -> 401 -> force refresh -> replayed terminal 401`.
- [x] Terminal refresh failure is reported exactly once.
- [x] iOS replay budget still prevents starting an additional replay attempt.
- [x] Focused SwiftPM pipeline tests pass.
- [x] Spec/parity and code-quality reviewers approve.

## Completion notes

- Implemented in iOS package commit `827466a` and consumed by iOS root commit `0e0a6e6`.
- Follow-up iOS refresh-failure cleanup gating was implemented in iOS root/package pointer updates after review found the concurrent cleanup race.
- Focused SwiftPM pipeline tests passed.

## Blocked by

None - can start immediately.
