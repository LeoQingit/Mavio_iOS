Status: complete
Label: complete

## What to build

Make the cross-platform real-backend release gate fail closed when either entire platform is skipped.

## Acceptance criteria

- [x] `MAVIO_RELEASE_GATE=1 MAVIO_SKIP_IOS=1` exits non-zero before test phases.
- [x] `MAVIO_RELEASE_GATE=1 MAVIO_SKIP_ANDROID=1` exits non-zero before test phases.
- [x] `MAVIO_RELEASE_GATE=1 MAVIO_SKIP_DEVICE_TESTS=1` remains rejected.
- [x] Non-release local runs may still skip one platform.
- [x] `Scripts/validate-network-ci-config.rb` enforces the fail-closed checks.

## Blocked by

None - can start immediately.
