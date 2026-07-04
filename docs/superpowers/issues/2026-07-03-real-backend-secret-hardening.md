Status: complete

## What to build

Make real-backend test runners fail closed for verification codes, inject secrets without logging them, and redact secret-bearing timeout diagnostics.

## Acceptance criteria

- [x] iOS wrapper passes verification code into simulator XCTest.
- [x] Timeout command rendering redacts verification-code values.
- [x] Android instrumentation does not receive the verification code as a runner argument.
- [x] iOS smoke tool uses the same verification-code precedence and opt-in fallback.
- [x] Simulator launchctl env cleanup runs even after partial real-backend env configuration.

## Verification

- `bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh`
- Red-team script probes confirmed `MAVIO_TEST_VERIFICATION_CODE` output is redacted in direct iOS real-backend logs and cross-platform phase logs.
- `bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh`

## Blocked by

None - can start immediately.
