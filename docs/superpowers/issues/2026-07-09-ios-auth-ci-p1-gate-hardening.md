# iOS Auth And CI Gate Hardening

Status: in-progress
Priority: P1/P2

## Scope

- Prevent refreshable protected requests from returning a stale iOS current token when `UserCore` changes during token access.
- Prevent stale login/auth responses from overwriting a newer logout, login-required transition, or login session.
- Keep iOS CI required-test validators synchronized with the app XCTest gate.
- Add SwiftPM package required-test execution guard.
- Add critical package coverage guard in addition to aggregate package coverage.

## Non-Scope

- URL, host, path, and baseURL input-defense deferrals.
- Gemini memory-backed upload hard cap.
- Android GitHub/remote configuration work.

## Acceptance

- New failing tests demonstrate the stale token and stale commit cases before implementation.
- CI scripts fail closed if required app/package tests are missing or skipped.
- Package coverage keeps aggregate threshold and adds explicit critical-file thresholds.
- Validation scripts pass after runner changes.
