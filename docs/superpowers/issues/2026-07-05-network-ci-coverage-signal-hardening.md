Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Harden CI and coverage signal for network release gates without requiring unavailable real-backend secrets or devices on PR/push.

## Acceptance criteria

- [x] Android `mavio-app-networking` has a coverage gate or explicit validator-backed threshold decision.
- [x] iOS `network-unit` platform jobs depend on the CI config gate or expose an aggregate check that cannot be misconfigured away.
- [x] Real-backend automatic PR/push execution remains a documented governance decision, not an accidental omission.
- [x] iOS and Android CI validators pass.
- [x] Local Gradle coverage/test commands pass.

## Completion notes

- `mavio-app-networking` now has a Jacoco line-coverage verification gate at 80%, with current measured baseline around 88.99%.
- `ios-unit`, `ios-coverage`, and `android-unit` now depend on `ci-config`; the validator also rejects a reverse `ci-config` dependency.
- `run-network-coverage.sh` runs app-networking Jacoco report and coverage verification, copies reports even after Gradle failure, and returns the original Gradle status.
- Real-backend PR/push automation remains intentionally absent; manual real-backend release verification stays documented separately.

## Blocked by

None - can start after release-gate semantics are updated.
