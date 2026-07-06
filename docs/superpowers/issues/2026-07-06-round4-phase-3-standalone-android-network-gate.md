## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: complete
Label: complete

Make standalone `mavio-network` fail closed in strict CI/release mode when `mavio-real-backend-test-support` is missing, while preserving local non-strict developer convenience.

## Acceptance criteria

- [x] `MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1` fails configuration if standalone `mavio-network` cannot include the sibling test-support module.
- [x] Non-strict local standalone checkout keeps the existing warning/exclude behavior.
- [x] Android CI validator proves the strict-mode gate exists and executes or source-checks the fail-closed path.
- [x] Android focused tests and validator pass.

## Completion notes

- Added a standalone temp-checkout validator probe that first proves non-strict mode still configures without sibling test support.
- Added the strict-mode probe that fails unless `MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1` rejects missing sibling test support.
- Implemented the fail-closed Gradle configuration in `mavio-network`.
- Android commits: `mavio-network` `5564bc5`, Android parent `1acd098`.
- Verified red before implementation: validator failed with `standalone mavio-network accepted MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1 without sibling test support`.
- Verified green after implementation:
  - `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
  - `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*RealBackend*'`

## Blocked by

- `2026-07-06-round4-phase-1-real-backend-secret-log-hardening.md`
