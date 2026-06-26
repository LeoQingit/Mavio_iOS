# Cross-Platform Real Backend: Documentation And Verification

Status: documented; final local verification blocked by missing JDK 17

## What to build

Document how to run and interpret the synchronized real-backend tests, then collect final verification evidence for both platforms.

## Acceptance criteria

- [x] `docs/network-real-backend-testing.md` documents default backend, fixed code, control-group mode, full mode, toolchain requirements, and failure interpretation.
- [ ] Android Gradle unit tests pass.
- [x] Android JVM real backend smoke passes or reports the exact local blocker.
- [x] Android instrumentation passes or reports the exact emulator/toolchain blocker.
- [x] iOS package tests, iOS CLI smoke, iOS App XCTest, and the synchronized runner pass or report the exact local blocker.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-runner.md`

## Verification notes

- `bash -n Scripts/run-cross-platform-network-tests.sh` passes.
- `swift test --package-path Packages/MavioNetwork` passes with 356 tests and 0 failures.
- `Scripts/run-cross-platform-network-tests.sh` fails in preflight with `missing JDK 17. Install JDK 17 or export JAVA_HOME before running Android Gradle tests.`
- `MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh` fails with the same missing JDK 17 preflight message. This confirms the fast control-group path is blocked before Emulator checks and before real-backend phases.
- Android Gradle unit tests, Android JVM real-backend smoke, Android instrumentation, iOS CLI smoke, iOS App XCTest, and the synchronized full run are not marked passed on this machine.
- The iOS-side runner checks the Android JDK unless Android is explicitly skipped, so iOS phases are also not reached by the default or `MAVIO_SKIP_DEVICE_TESTS=1` runs until JDK 17 is installed or exported.
