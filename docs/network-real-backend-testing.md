# Cross-Platform Real Backend Testing

The cross-platform runner exercises the iOS and Android network stacks against the testing backend. It targets `http://testing.api.mavio.ai:9000` by default and uses the fixed verification code `037941`. Override those only when you are deliberately testing another disposable backend:

```bash
MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000 \
MAVIO_TEST_VERIFICATION_CODE=037941 \
Scripts/run-cross-platform-network-tests.sh
```

## Fast Control Group

Use the fast control-group mode when you want backend and SDK-contract signal without booting Simulator or Emulator device phases:

```bash
MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh
```

This still runs preflight, iOS CLI smoke, and Android JVM smoke. It still requires the Android Gradle toolchain, including JDK 17.

## Full Synchronized Run

Use the full synchronized run when the local machine has both iOS and Android device toolchains ready:

```bash
Scripts/run-cross-platform-network-tests.sh
```

The runner executes these phases in order:

1. Preflight.
2. iOS CLI smoke.
3. Android JVM smoke.
4. iOS App XCTest through `Scripts/run-real-backend-tests.sh`.
5. Android instrumentation through `:mavio-android-test-host:connectedDebugAndroidTest`.

Each phase writes a log under `.real-backend-test-logs/` and the final summary reports `PASS`, `FAIL`, or `SKIP` with log paths.

## Toolchain Requirements

- Xcode command line tools with `xcrun` and `simctl`.
- Android SDK with `adb` and Android Emulator available through `ANDROID_HOME`, `ANDROID_SDK_ROOT`, or `MAVIO_ANDROID_HOME`.
- JDK 17, either exported through `JAVA_HOME` or discoverable by `/usr/libexec/java_home -v 17`.
- Android Gradle wrapper at the Android repo path, defaulting to `/Users/leoqin/Developer/Mavio/mavio_android/gradlew`.

## Failure Interpretation

- Both control groups fail: the testing backend or shared API contract is likely broken.
- One platform control group fails: start with that platform's implementation.
- iOS CLI passes but XCTest fails: investigate iOS Simulator, app target, or app wiring.
- Android JVM passes but instrumentation fails: investigate Android Emulator, APK installation, or app wiring.
- Preflight fails: fix the local toolchain before interpreting product behavior.

## Current Known Blocker

This machine currently lacks JDK 17. Android Gradle tests, Android instrumentation, and the full cross-platform runner stop at preflight until JDK 17 is installed and exported or discoverable. Because the iOS-side synchronized runner checks the Android toolchain unless `MAVIO_SKIP_ANDROID=1` is set, even iOS phases are not reached by the default or `MAVIO_SKIP_DEVICE_TESTS=1` runs on this machine.

## Safety

These tests create disposable accounts only. Cleanup verifies the generated account identity before deleting. Production is not targeted by the default configuration. Raw JWTs are not logged by the real-backend smoke tests or runner output.
