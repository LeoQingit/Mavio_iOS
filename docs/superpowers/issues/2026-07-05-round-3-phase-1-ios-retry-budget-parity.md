# Round 3 Phase 1: iOS Retry Budget Parity

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-3-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-3.md`

## What to build

Make iOS 401 replay consume the same shared retry budget as HTTP status retry and transient transport retry, matching Android observable behavior.

## Acceptance criteria

- [ ] iOS 401 replay recurses with the carried retry budget instead of resetting to `1`.
- [ ] The composite retry test expects Android parity: three requests, one sleep, and terminal transient failure after the shared budget is exhausted.
- [ ] Focused SwiftPM retry test passes.
- [ ] No URL/host/path/baseURL input-defense behavior changes.

## Blocked by

None - can start immediately.
