# Real-Backend Secret File Handoff

Status: ready-for-review

## What to build

Pass real-backend verification codes to every runner phase through file paths instead of child-process raw environment variables.

## Acceptance criteria

- [x] iOS CLI smoke, Android JVM smoke, iOS XCTest, and Android instrumentation accept `*_VERIFICATION_CODE_FILE`.
- [x] `run-cross-platform-network-tests.sh` does not pass raw verification-code variables to child phases.
- [x] Config loaders prefer file paths over raw env values and have unit tests.
- [x] CI validator rejects regressions.

## Blocked by

None - can start immediately.
