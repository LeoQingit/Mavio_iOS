# Cross-Platform Real Backend: Android Instrumentation

## What to build

Add an Android instrumentation test host that runs the same disposable account lifecycle inside an emulator or Android device through app-networking wiring.

## Acceptance criteria

- [ ] The Android root includes `:mavio-android-test-host`.
- [ ] The test host builds debug and debugAndroidTest APKs.
- [ ] `RealBackendInstrumentedTest` skips unless real backend execution is enabled.
- [ ] The enabled instrumentation run uses the testing backend and fixed code `037941`.
- [ ] The test uses `MavioAPIClient` app wiring rather than making `:mavio-network` depend on Android APIs.

## Blocked by

- `docs/superpowers/issues/2026-06-26-cross-platform-real-backend-android-jvm.md`
