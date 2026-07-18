# Retry Android replay-safe reads after mid-body disconnect

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 6

## What to build

Classify OkHttp's fixed-length HTTP/1 unexpected-end-of-stream failure as transient for endpoints that already satisfy the replay gate. Reuse the existing retry budget, timeout accounting, and backoff.

## Acceptance criteria

- [x] A replay-safe GET retries one truncated fixed-length response and returns the complete second response.
- [x] A non-replayable request remains single-attempt for the same failure.
- [x] Unrelated protocol errors remain terminal.
- [x] Attempt and timeout budgets remain shared and bounded.
- [x] Focused real-transport tests pass.

## Blocked by

None.

## Resolution

Truncated fixed-length body reads are classified as retryable transport failures only when endpoint replay rules permit retry (`0abfd17..bf512ab`).

## Verification

Real HTTP replay-safe and non-replayable controls passed; `NetworkPipelineTest` passed `237/237`. Independent review was clean.
