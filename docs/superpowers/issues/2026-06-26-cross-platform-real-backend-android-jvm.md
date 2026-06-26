# Cross-Platform Real Backend: Android JVM Smoke

Status: implemented in Android source; local Gradle and real-backend verification blocked by missing JDK 17

## What to build

Add shared Android real-backend lifecycle support and an opt-in Android JVM smoke test that runs the disposable account lifecycle against `http://testing.api.mavio.ai:9000`.

## Acceptance criteria

- [x] The Android root includes `:mavio-real-backend-test-support`.
- [x] `:mavio-network` has an opt-in `RealBackendLifecycleSmokeTest`.
- [x] The smoke test skips unless `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- [ ] The real backend run reaches the lifecycle completion step with verification code `037941`.
- [x] Disposable account cleanup verifies identity before delete.

## Blocked by

None - can start immediately.

## Verification notes

- Read-only Android repo inspection found `:mavio-real-backend-test-support` in `settings.gradle.kts`, `RealBackendLifecycleSmokeTest`, opt-in `MAVIO_RUN_REAL_BACKEND_TESTS` gating, default backend `http://testing.api.mavio.ai:9000`, fixed verification code `037941`, and identity-checked disposable account deletion.
- Android Gradle and real-backend execution are not verified on this machine because the iOS synchronized runner preflight fails before Android Gradle phases with missing JDK 17.
