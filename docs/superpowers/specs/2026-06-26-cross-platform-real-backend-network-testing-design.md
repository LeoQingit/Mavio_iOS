# Cross-Platform Real Backend Network Testing Design

## Context

The iOS repository already has opt-in real backend coverage against `http://testing.api.mavio.ai:9000`:

- `Tools/MavioBackendSmoke` runs a fast Swift CLI lifecycle smoke test.
- `MavioTests/RealBackendLifecycleTests.swift` runs the real backend lifecycle through App XCTest.
- `Scripts/run-real-backend-tests.sh` handles iOS Simulator discovery, boot, environment injection, and `xcodebuild test`.

The sibling Android repository at `/Users/leoqin/Developer/Mavio/mavio_android` currently contains:

- `:mavio-network`, a pure Kotlin/JVM network core.
- `:mavio-app-networking`, a Kotlin/JVM app glue module.
- Gradle/JUnit contract tests that verify the Android port matches iOS network behavior.

Android does not yet have equivalent real backend lifecycle tests, and it does not yet have an Android instrumentation host. The cross-platform test strategy must cover the same backend behavior on both platforms and must treat simulator/emulator reliability as part of the product, not as an external variable to ignore.

## Goals

- Cover Android with the same real backend lifecycle behavior currently covered on iOS.
- Add Android instrumentation real backend tests as a first-class cross-platform gate.
- Keep Android Kotlin/JVM real backend tests as a fast control group for backend and SDK contract diagnosis.
- Provide one synchronized runner that can execute iOS CLI smoke, Android JVM smoke, iOS App XCTest, and Android instrumentation.
- Make iOS Simulator and Android Emulator startup, timeout, diagnostics, and failure attribution explicit and repeatable.
- Keep ordinary unit tests offline by default; real backend tests remain opt-in.
- Preserve the new backend header contract on both platforms and do not reintroduce retired headers.

## Non-Goals

- Do not test production `https://api.mavio.ai`.
- Do not use real user accounts.
- Do not make Android `:mavio-network` depend on Android framework APIs.
- Do not replace platform tests with a single external black-box HTTP script.
- Do not make simulator or emulator failures acceptable without actionable diagnostics.
- Do not run destructive real backend flows in normal unit-test workflows.

## Approved Strategy

Use a dual-control-group plus dual-device-gate strategy:

1. iOS App XCTest remains the iOS app-wiring and real backend device-level gate.
2. Android adds a minimal instrumentation test host as the Android device-level gate.
3. iOS CLI smoke and Android Kotlin/JVM real backend smoke run as fast control groups.

The control groups identify backend contract and network framework failures quickly. The device gates prove the app-side wiring runs in a real platform test environment. A failure in device tests is not dismissed as simulator or emulator flakiness; the runner must capture enough diagnostics to make the next action clear.

## Android Test Host

Add a new Android module under the sibling Android root:

```text
/Users/leoqin/Developer/Mavio/mavio_android/
  mavio-android-test-host/
    build.gradle.kts
    src/main/AndroidManifest.xml
    src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt
```

The host should be minimal and exist only to run instrumentation tests. It should depend on `:mavio-app-networking` and transitively use `:mavio-network`.

This keeps Android framework dependencies out of the pure Kotlin/JVM network core while still letting the real backend lifecycle execute inside an Android emulator or device. The host may use a placeholder activity only if the selected Android Gradle Plugin configuration requires one.

## Shared Lifecycle Matrix

Both iOS and Android must cover the same backend behavior contract. The tests do not need to share source code, but they must execute the same logical lifecycle:

1. Request a register verification code with `POST /verifications`.
2. Register a disposable email account with `POST /sessions`.
3. Assert the JWT response is a non-empty Bearer token with a future expiry.
4. Fetch `GET /users/me` and assert email, username, password state, and user id.
5. Refresh the session with `POST /sessions/current/refresh`.
6. Fetch `GET /users/me` with the refreshed token and assert the same user id.
7. List sessions with `GET /sessions` and assert at least one current session.
8. List credits with `GET /users/me/credits` and assert the response decodes successfully.
9. Update username with `PATCH /users/me`.
10. Change password with `PUT /users/me/password`.
11. Verify the token from before the password change can no longer access `GET /users/me`.
12. Log in with the new password through `POST /sessions`.
13. Delete the account with `DELETE /users/me`.
14. Verify the deleted account token can no longer access `GET /users/me`.

Every destructive test must generate its own disposable account. Cleanup may delete only accounts whose identity has been verified as belonging to the current test run.

## Android JVM Real Backend Smoke

Add an opt-in Kotlin/JVM real backend smoke test in `:mavio-network` or a dedicated JVM test source owned by the Android network stack.

The smoke test should mirror the iOS CLI smoke flow and print compact progress with step indexes and labels. It should be skipped unless real backend execution is explicitly enabled.

Environment defaults and overrides:

- `MAVIO_TEST_BASE_URL`, defaulting to `http://testing.api.mavio.ai:9000`.
- `MAVIO_TEST_VERIFICATION_CODE`, defaulting to `037941`.
- `MAVIO_RUN_REAL_BACKEND_TESTS=1` to enable destructive backend calls.

The JVM smoke exists to distinguish backend or contract failures from Android emulator, APK install, or instrumentation failures.

## Android Instrumentation Real Backend Test

Add `RealBackendInstrumentedTest.kt` in the new Android test host.

The instrumentation test should:

- Use `:mavio-app-networking` app wiring where possible.
- Inject a debug testing environment pointing at `http://testing.api.mavio.ai:9000`.
- Supply Android test host device metadata through `DeviceInfoProvider`.
- Run the shared lifecycle matrix against the real backend.
- Assert the latest documented request header set is used and retired headers are absent.
- Skip unless `MAVIO_RUN_REAL_BACKEND_TESTS=1` or an equivalent instrumentation argument is present.

The instrumentation test should use the same disposable-account safety rules as the JVM smoke and iOS tests.

## Cross-Platform Runner

Add a synchronized runner under the iOS repository, for example:

```text
/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh
```

The runner should locate the sibling Android repository at `/Users/leoqin/Developer/Mavio/mavio_android` by default, with an override if needed.

The runner executes these phases:

1. Preflight diagnostics.
2. iOS Swift CLI real backend smoke.
3. Android Kotlin/JVM real backend smoke.
4. iOS Simulator App XCTest real backend test.
5. Android Emulator instrumentation real backend test.
6. Unified result summary.

Each phase must have a timeout, a clear command label, and an exit status captured for the final summary.

## Preflight Diagnostics

The runner must check and report:

- Xcode CLI availability.
- `xcrun simctl` availability.
- Android SDK path.
- `adb` availability.
- `emulator` availability.
- JDK 17 and `JAVA_HOME`.
- Android Gradle wrapper availability.
- Real backend base URL and verification code source.

If JDK 17 is missing, the runner must fail before Gradle execution with a clear diagnostic. On the current machine, the Android SDK, `adb`, and `emulator` are present, but Java is not discoverable from the shell.

## Simulator And Emulator Governance

The iOS side should continue to use `Scripts/run-real-backend-tests.sh` for App XCTest. The cross-platform runner may wrap it instead of duplicating all iOS Simulator logic.

The Android side must manage emulator execution explicitly:

- Prefer a booted emulator when one is available.
- Allow a concrete device id override through `MAVIO_ANDROID_DEVICE_ID`.
- Allow a fixed AVD name override through `MAVIO_ANDROID_AVD_NAME`.
- Create or start a dedicated AVD only when required SDK system images are available.
- Wait for `sys.boot_completed=1`.
- Wait for package manager responsiveness.
- Run instrumentation through the Gradle connected test task.
- Capture `adb devices -l`, key `getprop` output, instrumentation output, and a recent logcat excerpt on failure.
- Apply timeouts to emulator startup, adb waits, Gradle connected tests, and log collection.

No simulator or emulator command should be allowed to hang indefinitely.

## Environment Variables

The synchronized runner should support:

- `MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000`
- `MAVIO_TEST_VERIFICATION_CODE=037941`
- `MAVIO_RUN_REAL_BACKEND_TESTS=1`
- `MAVIO_IOS_SIM_ID`
- `MAVIO_REAL_BACKEND_SIM_ID`
- `MAVIO_ANDROID_DEVICE_ID`
- `MAVIO_ANDROID_AVD_NAME`
- `MAVIO_ANDROID_HOME`
- `ANDROID_HOME`
- `JAVA_HOME`
- `MAVIO_TEST_TIMEOUT_SECONDS`
- `MAVIO_SKIP_IOS=1`
- `MAVIO_SKIP_ANDROID=1`
- `MAVIO_SKIP_DEVICE_TESTS=1`

`MAVIO_SKIP_DEVICE_TESTS=1` runs only the iOS CLI and Android JVM control groups.

## Failure Attribution

The final summary should classify failures as:

- Backend contract or availability likely: iOS CLI smoke and Android JVM smoke fail.
- Platform implementation likely: one platform control group fails while the other passes.
- iOS Simulator or app wiring likely: iOS CLI passes but iOS App XCTest fails.
- Android Emulator or app wiring likely: Android JVM smoke passes but Android instrumentation fails.
- Local toolchain likely: preflight fails for Xcode, Android SDK, JDK, Gradle, `adb`, or `emulator`.

The output must include the failing phase, the exact command label, the base URL, the generated test email when available, and log paths for long command output.

## Safety Rules

- Real backend tests are disabled unless explicitly enabled.
- Tests generate unique disposable accounts.
- Tests never delete accounts whose identity has not been verified.
- Tests never log raw JWTs by default.
- Tests use the fixed testing verification code `037941`.
- Tests target the testing backend by default, not production.
- Both platforms must use the latest documented headers only.

## Verification Strategy

Implementation is complete only when there is fresh evidence for:

```sh
swift test --package-path Packages/MavioNetwork
./gradlew :mavio-network:test :mavio-app-networking:test
Tools/MavioBackendSmoke/.build/debug/MavioBackendSmoke
./gradlew :mavio-network:test --tests '*RealBackend*'
Scripts/run-real-backend-tests.sh
./gradlew :mavio-android-test-host:connectedDebugAndroidTest
Scripts/run-cross-platform-network-tests.sh
```

If the local toolchain blocks a phase, the result must state the precise missing tool or failing command and include the successful control-group evidence collected before the blocker.

## Open Decisions

- The Android test host module name is `:mavio-android-test-host` unless implementation discovers an Android Gradle Plugin naming or task constraint that makes a different minimal host shape preferable.
- Android instrumentation is part of the first cross-platform gate, not a deferred optional enhancement.
