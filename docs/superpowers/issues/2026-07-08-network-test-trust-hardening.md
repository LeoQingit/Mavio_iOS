Status: complete

## What to build

Improve test trust for coverage, fixture parity, and wiring behavior without changing URL/host/path/baseURL input defenses or Gemini memory-backed upload caps.

## Acceptance criteria

- [x] Android app-networking has critical-class coverage presence/per-class guardrails.
- [x] Contract fixture loader tests assert exact case counts and reject duplicate names instead of relying only on minimum counts.
- [x] Android CI requires external canonical fixtures while local isolated development can still use bundled fixtures.
- [x] High-risk source-string wiring guards are backed by behavior tests where existing injection points allow it.

## Blocked by

None - can start after or alongside CI hardening phases.
