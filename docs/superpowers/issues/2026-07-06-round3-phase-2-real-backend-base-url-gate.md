## What to build

Require explicit real-backend base URL configuration when `MAVIO_RELEASE_GATE=1`, while preserving local non-release fallback behavior.

Status: complete
Label: complete

## Acceptance criteria

- [x] Cross-platform runner rejects release-gate mode with no explicit base URL.
- [x] Ruby validator has a behavior probe for that rejection.
- [x] Swift smoke config rejects release-gate mode with no explicit base URL.
- [x] Android real-backend config rejects release-gate mode with no explicit base URL.
- [x] Local non-release fallback remains available.

## Completion notes

- `Scripts/run-cross-platform-network-tests.sh` and `Scripts/run-real-backend-tests.sh` now fail before test phases when `MAVIO_RELEASE_GATE=1` and both base URL aliases are missing or empty.
- `Scripts/validate-network-ci-config.rb` has behavior probes for both release-gate base URL rejections; existing skip fail-closed probes now provide an explicit base URL so they continue testing skip behavior.
- `SmokeConfiguration.load(environment:)` and Android `RealBackendConfiguration.fromEnvironment` share the same release-gate rule while preserving non-release local fallback.
- iOS app-hosted `RealBackendConfiguration` in `MavioTests/RealBackendLifecycleTests.swift` now enforces the same release-gate rule for direct XCTest runs.
- Android instrumentation now forwards `MAVIO_RELEASE_GATE` as `mavioReleaseGate`; both the test-host Gradle configuration and the instrumented test refuse the default base URL when release-gate mode is active.
- Verified `ruby Scripts/validate-network-ci-config.rb`, `swift test --package-path Tools/MavioBackendSmoke`, and `./gradlew :mavio-network:test --tests '*RealBackend*'`.
- Verified direct `run-real-backend-tests.sh` fails immediately with the expected base URL error under release-gate mode with no explicit base URL.
- Verified `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/RealBackendConfigurationTests CODE_SIGNING_ALLOWED=NO`.
- Verified `MAVIO_RELEASE_GATE=1` with no explicit base URL fails during `:mavio-android-test-host:tasks` configuration with the expected error.
- Additional `:mavio-android-test-host:compileDebugAndroidTestKotlin` verification is currently blocked by existing dependency-verification metadata for AGP `aapt2-9.2.1-15009934`, before Kotlin compilation.

## Blocked by

None - can start immediately.
