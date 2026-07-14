# Preserve Android upload progress across transport retry

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 8

## What to build

Separate per-attempt progress quiescence from logical-request disposal. A retryable transport failure waits for accepted callback work without stopping the mailbox reused by the next attempt.

## Acceptance criteria

- [ ] A real retryable upload transport failure followed by success preserves monotonic progress.
- [ ] The logical request emits exactly one terminal `1.0` after successful retry.
- [ ] Progress cancellation or fatal failure that wins before retry still prevents the next attempt.
- [ ] Terminal failure and logical cancellation still dispose of the mailbox and release observer references.
- [ ] Focused pipeline and OkHttp transport tests pass.

## Blocked by

- `docs/superpowers/issues/2026-07-14-android-accepted-status-full-body.md`

