# Network CI Gate Hardening

Status: ready-for-review

## What to build

Close false-green gaps in network CI scripts and validators without changing URL/baseURL allowlist policy.

## Acceptance criteria

- [x] Real-backend workflow runs network CI configuration validation before secret-bearing tests.
- [x] Network unit and cross-platform runners fail when all platform phases are skipped.
- [x] Coverage runner uses validated configurable timeout cleanup grace.
- [x] Ruby validator catches regressions for all of the above.

## Blocked by

None - can start immediately.

## Verification

- `ruby Scripts/validate-network-ci-config.rb`
- `bash -n Scripts/run-network-coverage.sh Scripts/run-network-unit-tests.sh Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh`
- `MAVIO_SKIP_IOS=1 MAVIO_SKIP_ANDROID=1 Scripts/run-network-unit-tests.sh` fails with the all-skip guard.
- `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1 MAVIO_SKIP_IOS=1 MAVIO_SKIP_ANDROID=1 MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh` fails with the all-skip guard.
- `MAVIO_SKIP_IOS=1 MAVIO_SKIP_ANDROID=1 Scripts/run-network-coverage.sh` fails with the all-skip guard.
