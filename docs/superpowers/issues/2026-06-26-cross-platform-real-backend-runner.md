# Cross-Platform Real Backend: Synchronized Runner

Status: complete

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
- 2026-06-30: JDK 17 is available at `/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`; use explicit `JAVA_HOME`/`PATH`.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh` passes preflight, iOS CLI smoke, and Android JVM smoke; device phases are skipped by design.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" MAVIO_ANDROID_AVD_NAME=Mavio_API_35 Scripts/run-cross-platform-network-tests.sh` passes all phases: preflight, iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation. Logs: `.real-backend-test-logs/20260630-081847`.
