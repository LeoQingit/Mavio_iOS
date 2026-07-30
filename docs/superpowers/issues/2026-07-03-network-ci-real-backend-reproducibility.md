# Network CI And Real-Backend Reproducibility

Status: complete
Label: complete

## Parent

2026-07-03 multi-agent dual-platform network runtime review.

## What to build

Make current CI/test evidence reproducible by formalizing Android Gradle wrapper checksum and making real-backend verification code configuration fail closed in CI/real-backend mode.

## Acceptance criteria

- [x] Android Gradle 9.4.1 wrapper has the official `distributionSha256Sum`.
- [x] Real-backend runners read explicit verification code env vars.
- [x] Missing verification code fails before network calls unless local opt-in fallback is set.
- [x] Android disposable usernames include a UUID-derived suffix and remain within backend constraints.
- [x] CI config validation remains green.

## Verification

- `bash -n Scripts/run-cross-platform-network-tests.sh`
- Missing verification code smoke exits before phases with a clear error.
- `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1 MAVIO_SKIP_IOS=1 MAVIO_SKIP_ANDROID=1 MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh`
- `xcodebuild test -scheme Mavio -only-testing:MavioTests/RealBackendConfigurationTests -destination 'platform=iOS Simulator,name=iPhone 17'`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew :mavio-network:test --tests 'com.mavio.network.RealBackendAccountTest' :mavio-android-test-host:assembleDebug --write-locks`

## Blocked by

None - can start immediately.
