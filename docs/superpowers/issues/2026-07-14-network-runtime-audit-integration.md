# Integrate and gate the 2026-07-14 runtime audit fixes

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 9

## What to build

Integrate the seven runtime fixes across both repositories, register only independent required-runtime sentinels, run source-identical local gates, and obtain independent multi-agent review before closing the batch.

## Acceptance criteria

- [ ] Focused regressions and neighboring controls pass for every runtime fix.
- [ ] Full iOS package and app network suites pass, aside from explicitly recorded pre-existing out-of-scope blockers.
- [ ] Full Android network/app tests and checks pass.
- [ ] Required-runtime registries and shared contract manifests remain synchronized.
- [ ] Four-repository diff checks pass.
- [ ] Independent final reviewers report no unresolved P1/P2 issue introduced or exposed by the batch.

## Blocked by

- `docs/superpowers/issues/2026-07-14-ios-refresh-commit-target-identity.md`
- `docs/superpowers/issues/2026-07-14-ios-accepted-status-full-body.md`
- `docs/superpowers/issues/2026-07-14-ios-backend-scanner-linear-work.md`
- `docs/superpowers/issues/2026-07-14-android-scoped-auth-close-ownership.md`
- `docs/superpowers/issues/2026-07-14-android-refresh-post-cleanup-cancellation.md`
- `docs/superpowers/issues/2026-07-14-android-mid-body-disconnect-retry.md`
- `docs/superpowers/issues/2026-07-14-android-accepted-status-full-body.md`
- `docs/superpowers/issues/2026-07-14-android-upload-progress-transport-retry.md`
