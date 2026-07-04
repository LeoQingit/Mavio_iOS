Status: ready-for-review

## What to build

Give `Tools/MavioBackendSmoke` normal unit-test coverage and include those tests in the iOS network unit gate.

## Acceptance criteria

- [x] Smoke configuration precedence is unit tested.
- [x] Missing verification code fails closed unless local fallback is explicitly enabled.
- [x] The iOS network unit runner executes the backend smoke tool tests.
- [x] The CI validator fails if the runner drops the smoke tool phase.

## Verification

- `swift test` in `Tools/MavioBackendSmoke` passed with 5 tests.
- `ruby Scripts/validate-network-ci-config.rb` passed.

## Blocked by

None.
