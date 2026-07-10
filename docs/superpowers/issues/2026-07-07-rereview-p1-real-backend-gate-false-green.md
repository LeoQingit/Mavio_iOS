Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

Prevent real-backend configuration checks from being skipped with opt-in lifecycle tests, and make release-gate real-backend paths fail closed when execution prerequisites are missing.

## Acceptance criteria

- [x] iOS pure configuration negative tests execute without `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- [x] iOS real external-service lifecycle tests remain opt-in.
- [x] Android release-gate path fails if real-backend support/env/execution signal is missing.
- [x] CI validator covers the fail-closed behavior.

## Verification

- GREEN: `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'id=53A7EADB-933B-439D-94E5-E2B24A3905CF' -only-testing:MavioTests/RealBackendConfigurationTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO` passed 18 tests without `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- GREEN/OPT-IN: `xcodebuild test ... -only-testing:MavioTests/RealBackendLifecycleTests ...` passed with 1 skipped test and did not hit the real backend without `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- EXPECTED FAILURE: `MAVIO_RELEASE_GATE=1 MAVIO_SKIP_DEVICE_TESTS=1 MAVIO_TEST_BASE_URL=https://release-gate.example.test MAVIO_TEST_VERIFICATION_CODE=123456 bash Scripts/run-cross-platform-network-tests.sh` failed with `refusing to pass with MAVIO_RELEASE_GATE=1 and MAVIO_SKIP_DEVICE_TESTS=1`.
- GREEN: `ruby Scripts/validate-network-ci-config.rb` passed.
- GREEN: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" bash Scripts/validate-network-ci-config.sh` passed in the Android repo.

## Blocked by

None - can start immediately.
