# Cross-Platform Real Backend: Documentation And Verification

## What to build

Document how to run and interpret the synchronized real-backend tests, then collect final verification evidence for both platforms.

## Acceptance criteria

- [ ] `docs/network-real-backend-testing.md` documents default backend, fixed code, control-group mode, full mode, toolchain requirements, and failure interpretation.
- [ ] Android Gradle unit tests pass.
- [ ] Android JVM real backend smoke passes or reports the exact local blocker.
- [ ] Android instrumentation passes or reports the exact emulator/toolchain blocker.
- [ ] iOS package tests, iOS CLI smoke, iOS App XCTest, and the synchronized runner pass or report the exact local blocker.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-runner.md`
