Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Make the real-backend workflow provision the Android AVD required by the synchronized runner so Android instrumentation does not depend on hidden CI runner state.

## Acceptance criteria

- [x] The workflow creates or verifies the default `MavioNetworkApiTest` AVD before running synchronized tests.
- [x] `Scripts/validate-network-ci-config.rb` fails if AVD provisioning is removed.
- [x] Existing real-backend workflow skip guards remain intact.

## Completion notes

- Added a `Provision Android AVD` workflow step that installs Android API 35 emulator dependencies and creates `MavioNetworkApiTest` for the runner architecture.
- Added validator coverage for the provisioning step, Android system image package, and default AVD name.
- Verified with `ruby Scripts/validate-network-ci-config.rb`.

## Blocked by

None - can start immediately.
