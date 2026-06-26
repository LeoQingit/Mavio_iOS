# Cross-Platform Real Backend: Android Instrumentation

Status: implemented in Android source; local instrumentation verification blocked by missing JDK 17

## What to build

Add an Android instrumentation test host that runs the same disposable account lifecycle inside an emulator or Android device through app-networking wiring.

## Acceptance criteria

- [x] The Android root includes `:mavio-android-test-host`.
- [ ] The test host builds debug and debugAndroidTest APKs.
- [x] `RealBackendInstrumentedTest` skips unless real backend execution is enabled.
- [x] The enabled instrumentation run uses the testing backend and fixed code `037941`.
- [x] The test uses `MavioAPIClient` app wiring rather than making `:mavio-network` depend on Android APIs.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`

## Verification notes

- Read-only Android repo inspection found `:mavio-android-test-host`, `RealBackendInstrumentedTest`, instrumentation arguments for `http://testing.api.mavio.ai:9000` and `037941`, and app-level `MavioAPIClient.makeTestingClient` wiring.
- APK build and instrumentation execution are not verified on this machine because JDK 17 is missing and the synchronized runner stops at preflight before Gradle or Emulator phases.
