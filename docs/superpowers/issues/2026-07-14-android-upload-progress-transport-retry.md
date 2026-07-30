# Preserve Android upload progress across transport retry

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 8

## What to build

Separate per-attempt progress quiescence from logical-request disposal. A retryable transport failure waits for accepted callback work without stopping the mailbox reused by the next attempt.

## Acceptance criteria

- [x] A real retryable upload transport failure followed by success preserves monotonic progress.
- [x] The logical request emits exactly one terminal `1.0` after successful retry.
- [x] Progress cancellation or fatal failure that wins before retry still prevents the next attempt.
- [x] Terminal failure and logical cancellation still dispose of the mailbox and release observer references.
- [x] Focused pipeline and OkHttp transport tests pass.

## Blocked by

Resolved dependency: `docs/superpowers/issues/2026-07-14-android-accepted-status-full-body.md`.

## Resolution

Upload progress now remains owned by the logical request across transport attempts and emits one terminal completion (`ef7770d..e8a9bed`).

## Verification

Real OkHttp retry, monotonicity, cancellation/fatal precedence, and disposal regressions passed; combined pipeline and transport tests passed `336/336`. Independent review was clean.
