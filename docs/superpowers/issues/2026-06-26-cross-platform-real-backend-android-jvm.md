# Cross-Platform Real Backend: Android JVM Smoke

Status: complete

## What to build

Add shared Android real-backend lifecycle support and an opt-in Android JVM smoke test that runs the disposable account lifecycle against `http://testing.api.mavio.ai:9000`.

## Acceptance criteria

- [x] The Android root includes `:mavio-real-backend-test-support`.
- [x] `:mavio-network` has an opt-in `RealBackendLifecycleSmokeTest`.
- [x] The smoke test skips unless `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- [x] The real backend run reaches the lifecycle completion step with verification code `037941`.
- [x] Disposable account cleanup verifies identity before delete.

## Blocked by

None - can start immediately.

## Verification notes

- Read-only Android repo inspection found `:mavio-real-backend-test-support` in `settings.gradle.kts`, `RealBackendLifecycleSmokeTest`, opt-in `MAVIO_RUN_REAL_BACKEND_TESTS` gating, default backend `http://testing.api.mavio.ai:9000`, fixed verification code `037941`, and identity-checked disposable account deletion.
- 2026-06-30: Android JVM smoke initially exposed two test-data/probe issues after JDK 17 was exported:
  - Random UUID-derived usernames could trip backend offensive-language validation.
  - Old-token invalidation probing used a refreshable endpoint, causing password-change-invalidated tokens to hit refresh semantics instead of directly verifying unauthorized access.
- Fixed Android real-backend support to generate fixed safe short usernames and probe `/users/me` with `.NoRefresh` for invalid-token checks.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.RealBackendAccountTest` passes.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" MAVIO_RUN_REAL_BACKEND_TESTS=1 ./gradlew :mavio-network:test --tests com.mavio.network.RealBackendLifecycleSmokeTest` passes.
- Full synchronized runner with `MAVIO_ANDROID_AVD_NAME=Mavio_API_35` passes Android JVM smoke. Logs: `.real-backend-test-logs/20260630-081847/Android_JVM_smoke.log`.
