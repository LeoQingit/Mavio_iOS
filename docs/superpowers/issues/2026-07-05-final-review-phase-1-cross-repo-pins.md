# Final Review Phase 1: Cross-Repo Pins and Tracker Metadata

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Bring cross-repo CI pins and issue caveats back in sync after the final network review.

## Acceptance criteria

- [x] Android `.github/network-ci/ios-ref.txt` matches the current reviewed iOS commit at the time this phase is committed.
- [x] Android issue caveats refer to the iOS repo's `.github/network-ci/android-ref.txt` when describing the Android checkout ref used by iOS CI.
- [x] Android network CI/dependency-verification validators still pass.
- [x] No URL/host/path/baseURL input-defense behavior is changed.

## Completion notes

- Android commit `9d1dab3` updated `.github/network-ci/ios-ref.txt` to iOS commit `1be9179`.
- Android validators passed: `validate-network-ci-config.sh`, `validate-gradle-dependency-verification.sh`, and `validate-gradle-dependency-verification-tests.sh`.
- Final cross-repo pins will be refreshed again in Phase 8 after all remaining commits land.

## Blocked by

None.
