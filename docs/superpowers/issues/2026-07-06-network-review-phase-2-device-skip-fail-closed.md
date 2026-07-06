Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Add release-gate mode to the cross-platform real-backend runner so device phases cannot be skipped while producing release evidence.

## Acceptance criteria

- [ ] `MAVIO_RELEASE_GATE=1 MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh` exits non-zero.
- [ ] The GitHub real-backend workflow sets release-gate mode.
- [ ] Local non-release control-group runs can still opt into `MAVIO_SKIP_DEVICE_TESTS=1`.

## Blocked by

- `2026-07-06-network-review-phase-1-real-backend-avd-gate.md`
