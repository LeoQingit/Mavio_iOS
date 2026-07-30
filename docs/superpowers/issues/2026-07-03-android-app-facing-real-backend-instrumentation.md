Status: complete

## What to build

Make Android real-backend instrumentation exercise the app-facing networking facade and keep verification secrets in app-private test storage.

## Acceptance criteria

- [x] Android instrumentation constructs real-backend clients through `MavioAPIClient.makeTestingClient(...)`.
- [x] Token-scoped cleanup clients use the same app-facing facade path.
- [x] The cross-platform runner writes the Android verification-code file through `run-as` into the test package files directory.
- [x] Cleanup after password mutation can recover by signing in with the updated password before deleting the account.
- [x] `:mavio-android-test-host:compileDebugAndroidTestKotlin` passes.

## Blocked by

Complete.

## Completion notes

- Android test-host instrumentation compile passed with Android Studio JBR.
- Device/HITL execution remains environment-dependent and was not run in this pass.
