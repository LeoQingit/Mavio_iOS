Status: ready-for-review

## What to build

Fix Android transport response-body collection so OkHttp timeout/cancel IO failures are not misclassified as coroutine cancellation, while fatal JVM `Error`s cannot be swallowed by completion races.

## Acceptance criteria

- [x] Timeout/canceled IO during body collection surfaces as `NetworkError.RequestFailed` unless coroutine cancellation or transport close explicitly requested cancellation.
- [x] Fatal `Error` escapes even if callback completion races with an already completed continuation.
- [x] Targeted Android transport tests cover both behaviors.

## Verification

- Worker red check confirmed the new tests failed before the production fix.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon :test --tests 'com.mavio.network.OkHttpTransportTest'` passed in the Android network module.

## Blocked by

None - can start immediately.
