# Cross-Platform Real Backend: Synchronized Runner

Status: implemented; local verification blocked by missing JDK 17

## What to build

Add a single iOS-side runner that executes iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation with explicit preflight diagnostics and simulator/emulator timeout handling.

## Acceptance criteria

- [x] The runner checks Xcode, `simctl`, Android SDK, `adb`, `emulator`, Gradle wrapper, and JDK 17 before long-running phases.
- [x] The runner supports control-group-only mode through `MAVIO_SKIP_DEVICE_TESTS=1`.
- [x] The runner wraps iOS App XCTest through `Scripts/run-real-backend-tests.sh`.
- [x] The runner starts or validates an Android emulator/device before instrumentation.
- [x] The final summary reports PASS or FAIL for each phase and includes log paths.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`
- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-instrumentation.md`

## Verification notes

- `bash -n Scripts/run-cross-platform-network-tests.sh` passes.
- `Scripts/run-cross-platform-network-tests.sh` reaches preflight and fails with `missing JDK 17. Install JDK 17 or export JAVA_HOME before running Android Gradle tests.`
- `MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh` reaches the same JDK 17 preflight failure, confirming the current blocker is JDK 17 rather than Emulator startup.
