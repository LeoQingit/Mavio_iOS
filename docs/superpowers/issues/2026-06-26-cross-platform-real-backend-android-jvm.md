# Cross-Platform Real Backend: Android JVM Smoke

## What to build

Add shared Android real-backend lifecycle support and an opt-in Android JVM smoke test that runs the disposable account lifecycle against `http://testing.api.mavio.ai:9000`.

## Acceptance criteria

- [ ] The Android root includes `:mavio-real-backend-test-support`.
- [ ] `:mavio-network` has an opt-in `RealBackendLifecycleSmokeTest`.
- [ ] The smoke test skips unless `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- [ ] The real backend run reaches the lifecycle completion step with verification code `037941`.
- [ ] Disposable account cleanup verifies identity before delete.

## Blocked by

None - can start immediately.
