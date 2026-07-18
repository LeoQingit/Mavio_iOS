# Cross-Platform Real Backend Testing

The cross-platform runner exercises the iOS and Android network stacks against the testing backend at `https://testing.api.volosophy.ai` by default. Release builds use `https://api.volosophy.ai`. Both origins are HTTPS and have no explicit port. The runner fails closed unless a verification code is provided. Use `MAVIO_TEST_VERIFICATION_CODE` or `MAVIO_REAL_BACKEND_VERIFICATION_CODE`; `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1` is only for a local manual fallback. Explicit `http://` real-backend URLs require `MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1` for isolated local testing.

## API Contract

The approved source is Volosophy OpenAPI `0.5.1`. The canonical JSON SHA-256 for both production and testing is `89ff6097296bcd9b548871e669d09f9be599781b21bb6c313df1cf25c47505d7`.

The 15-path surface is:

| Path | Methods |
| --- | --- |
| `/sessions` | `POST`, `GET` |
| `/sessions/current` | `DELETE` |
| `/sessions/current/refresh` | `POST` |
| `/sessions/{id}` | `DELETE` |
| `/users/me` | `GET`, `PATCH`, `DELETE` |
| `/users/me/avatar` | `PUT` |
| `/users/me/credits` | `GET` |
| `/users/me/credits/notices` | `GET` |
| `/users/me/credits/notices/read` | `POST` |
| `/users/me/invite/redeem` | `POST` |
| `/users/me/email` | `PUT` |
| `/users/me/email/bind` | `POST` |
| `/users/me/password` | `PUT` |
| `/users/password/reset` | `POST` |
| `/verifications` | `POST` |

Avatar upload is authenticated raw-byte `PUT` with `application/octet-stream`; credit notices can decode JSON `null`; mark-read posts `{"id": String}` and receives an empty success response. Scalar credentials are runtime-only secrets: never commit, log, or copy them into tests or documentation.

```bash
read -rsp "Mavio test verification code: " MAVIO_TEST_VERIFICATION_CODE
export MAVIO_TEST_VERIFICATION_CODE
Scripts/run-cross-platform-network-tests.sh
```

## Fast Control Group

Use the fast control-group mode when you want backend and SDK-contract signal without booting Simulator or Emulator device phases:

```bash
read -rsp "Mavio test verification code: " MAVIO_TEST_VERIFICATION_CODE
export MAVIO_TEST_VERIFICATION_CODE
MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh
```

This still runs preflight, iOS CLI smoke, and Android JVM smoke. It still requires the Android Gradle toolchain, including JDK 17.

## Full Synchronized Run

Use the full synchronized run when the local machine has both iOS and Android device toolchains ready:

```bash
read -rsp "Mavio test verification code: " MAVIO_TEST_VERIFICATION_CODE
export MAVIO_TEST_VERIFICATION_CODE
Scripts/run-cross-platform-network-tests.sh
```

The runner executes these phases in order:

1. Preflight.
2. iOS CLI smoke.
3. Android JVM smoke.
4. iOS App XCTest through `Scripts/run-real-backend-tests.sh`.
5. Android instrumentation through `:mavio-android-test-host:connectedDebugAndroidTest`.

Each phase writes a log under `.real-backend-test-logs/` and the final summary reports `PASS`, `FAIL`, or `SKIP` with log paths.

## Release Gate Policy

`.github/workflows/network-real-backend.yml` is intentionally `workflow_dispatch` only. It is a manual release gate, not a push or pull-request trigger, because it depends on real backend state, device/simulator availability, and short-lived verification secrets.

Run the workflow before promoting a release candidate that changes network runtime behavior, auth/session handling, upload behavior, request preparation, retry policy, or cross-platform contract fixtures. Do not add automatic triggers unless a separate HITL decision approves the backend cost, secret handling, and device capacity tradeoffs.

## Toolchain Requirements

- Xcode command line tools with `xcrun` and `simctl`.
- Android SDK with `adb` and Android Emulator available through `ANDROID_HOME`, `ANDROID_SDK_ROOT`, or `MAVIO_ANDROID_HOME`.
- JDK 17 or newer, either exported through `JAVA_HOME` or discoverable by `/usr/libexec/java_home -v 17`.
- Android Gradle wrapper at the Android repo path, defaulting to `/Users/leoqin/Developer/Mavio/mavio_android/gradlew`.

## Failure Interpretation

- Both control groups fail: the testing backend or shared API contract is likely broken.
- One platform control group fails: start with that platform's implementation.
- iOS CLI passes but XCTest fails: investigate iOS Simulator, app target, or app wiring.
- Android JVM passes but instrumentation fails: investigate Android Emulator, APK installation, or app wiring.
- Preflight fails: fix the local toolchain before interpreting product behavior.

## Current Known Blocker

No current machine-specific blocker is recorded here. If preflight fails, fix the reported local Xcode, Android SDK, adb, or JDK issue before interpreting backend behavior.

## Safety

These tests create disposable accounts only. Cleanup verifies the generated account identity before deleting. Production is not targeted by the default configuration. Raw JWTs are not logged by the real-backend smoke tests or runner output. Avoid putting verification codes directly in shell commands because interactive shell history can retain them.
