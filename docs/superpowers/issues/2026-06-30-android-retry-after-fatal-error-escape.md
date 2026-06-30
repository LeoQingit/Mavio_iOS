# Android Retry-After Fatal Error Escape

Status: ready-for-agent

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, M3 residual after F1 HTTP status retry.

Related issue: `docs/superpowers/issues/2026-06-30-android-fatal-jvm-errors-escape-network-recovery.md`

Spec: `docs/superpowers/specs/2026-06-30-android-retry-after-fatal-error-escape-design.md`

Plan: `docs/superpowers/plans/2026-06-30-android-retry-after-fatal-error-escape.md`

## What to build

Android `Retry-After` parsing for HTTP 429/503 retry decisions must not convert fatal JVM `Error` instances into normal parse misses that fall back to exponential retry. Recoverable parsing failures should keep the existing fallback behavior.

## Acceptance criteria

- [ ] A fatal `Error` thrown by the injected `clockMillis` while parsing HTTP-date `Retry-After` escapes unchanged.
- [ ] Invalid or unparseable `Retry-After` values still fall back to the existing exponential retry delay.
- [ ] Existing delta-seconds `Retry-After` behavior remains unchanged.
- [ ] No public API, replay policy, URL/host/path/baseURL, or retry budget changes are introduced.
- [ ] Focused Android network test proves the fatal path fails before implementation and passes after.
- [ ] Android network module tests pass.

## Blocked by

None - can start immediately.
