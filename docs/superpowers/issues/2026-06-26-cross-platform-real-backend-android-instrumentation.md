# Cross-Platform Real Backend: Android Instrumentation

Status: complete

## What to build

Add an Android instrumentation test host that runs the same disposable account lifecycle inside an emulator or Android device through app-networking wiring.

## Acceptance criteria

- [x] The Android root includes `:mavio-android-test-host`.
- [x] The test host builds debug and debugAndroidTest APKs.
- [x] `RealBackendInstrumentedTest` skips unless real backend execution is enabled.
- [x] The enabled instrumentation run uses the testing backend and fixed code `037941`.
- [x] The test uses `MavioAPIClient` app wiring rather than making `:mavio-network` depend on Android APIs.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`

## Verification notes

- Read-only Android repo inspection found `:mavio-android-test-host`, `RealBackendInstrumentedTest`, instrumentation arguments for `http://testing.api.mavio.ai:9000` and `037941`, and app-level `MavioAPIClient.makeTestingClient` wiring.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-android-test-host:assembleDebug :mavio-android-test-host:assembleDebugAndroidTest` passes.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" MAVIO_ANDROID_AVD_NAME=Mavio_API_35 Scripts/run-cross-platform-network-tests.sh` passes Android instrumentation against `Mavio_API_35`. Logs: `.real-backend-test-logs/20260630-081847/Android_instrumentation.log`.
