# Real-backend phase timeout should leave cleanup budget

Status: complete

## What to build

The cross-platform real-backend runner should keep each phase bounded without using an outer timeout so tight that child test/install/push timeouts can kill cleanup and secret/device teardown.

## Acceptance criteria

- [x] `run_phase` uses phase-specific emergency timeout budgets larger than child phase timeout plus cleanup grace.
- [x] Android instrumentation budget covers boot, install, secret push, test execution, diagnostics, and cleanup grace.
- [x] CI validation checks the timeout-shape and Android budget contract.
- [x] Shell syntax and CI validator pass.

## Verification

- `bash -n Scripts/run-cross-platform-network-tests.sh && ruby Scripts/validate-network-ci-config.rb`

## Blocked by

None - can start immediately.
