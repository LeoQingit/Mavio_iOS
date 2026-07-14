# Retry Android replay-safe reads after mid-body disconnect

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 6

## What to build

Classify OkHttp's fixed-length HTTP/1 unexpected-end-of-stream failure as transient for endpoints that already satisfy the replay gate. Reuse the existing retry budget, timeout accounting, and backoff.

## Acceptance criteria

- [ ] A replay-safe GET retries one truncated fixed-length response and returns the complete second response.
- [ ] A non-replayable request remains single-attempt for the same failure.
- [ ] Unrelated protocol errors remain terminal.
- [ ] Attempt and timeout budgets remain shared and bounded.
- [ ] Focused real-transport tests pass.

## Blocked by

None - can start immediately.

