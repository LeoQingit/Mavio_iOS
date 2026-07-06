Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Make the real-backend workflow provision the Android AVD required by the synchronized runner so Android instrumentation does not depend on hidden CI runner state.

## Acceptance criteria

- [ ] The workflow creates or verifies the default `MavioNetworkApiTest` AVD before running synchronized tests.
- [ ] `Scripts/validate-network-ci-config.rb` fails if AVD provisioning is removed.
- [ ] Existing real-backend workflow skip guards remain intact.

## Blocked by

None - can start immediately.
