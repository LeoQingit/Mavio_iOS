# Cross-Platform Real Backend: Documentation And Verification

Status: complete

## What to build

Document how to run and interpret the synchronized real-backend tests, then collect final verification evidence for both platforms.

## Acceptance criteria

- [x] `docs/network-real-backend-testing.md` documents default backend, fixed code, control-group mode, full mode, toolchain requirements, and failure interpretation.
- [x] Android Gradle unit tests pass.
- [x] Android JVM real backend smoke passes or reports the exact local blocker.
- [x] Android instrumentation passes or reports the exact emulator/toolchain blocker.
- [x] iOS package tests, iOS CLI smoke, iOS App XCTest, and the synchronized runner pass or report the exact local blocker.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-runner.md`

## Verification notes

- `bash -n Scripts/run-cross-platform-network-tests.sh` passes.
- `swift test --package-path Packages/MavioNetwork` passes with 356 tests and 0 failures.
- 2026-06-30: Final local verification completed with explicit JDK 17 and Android AVD `Mavio_API_35`.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoader*' --tests '*Header*' --tests '*Redirect*' --tests '*SSRF*'` passes.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test` passes.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-android-test-host:assembleDebug :mavio-android-test-host:assembleDebugAndroidTest` passes.
- `swift test --package-path Tools/MavioBackendSmoke --filter DisposableAccountTests` passes.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" MAVIO_ANDROID_AVD_NAME=Mavio_API_35 Scripts/run-cross-platform-network-tests.sh` passes all phases: preflight, iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation. Logs: `.real-backend-test-logs/20260630-081847`.
