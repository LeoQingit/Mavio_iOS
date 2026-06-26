# Cross-Platform Real Backend: Synchronized Runner

## What to build

Add a single iOS-side runner that executes iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation with explicit preflight diagnostics and simulator/emulator timeout handling.

## Acceptance criteria

- [ ] The runner checks Xcode, `simctl`, Android SDK, `adb`, `emulator`, Gradle wrapper, and JDK 17 before long-running phases.
- [ ] The runner supports control-group-only mode through `MAVIO_SKIP_DEVICE_TESTS=1`.
- [ ] The runner wraps iOS App XCTest through `Scripts/run-real-backend-tests.sh`.
- [ ] The runner starts or validates an Android emulator/device before instrumentation.
- [ ] The final summary reports PASS or FAIL for each phase and includes log paths.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`
- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-instrumentation.md`
