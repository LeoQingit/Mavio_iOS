# Final Review Phase 1: Cross-Repo Pins and Tracker Metadata

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Bring cross-repo CI pins and issue caveats back in sync after the final network review.

## Acceptance criteria

- [ ] Android `.github/network-ci/ios-ref.txt` matches the current reviewed iOS commit at the time this phase is committed.
- [ ] Android issue caveats refer to the iOS repo's `.github/network-ci/android-ref.txt` when describing the Android checkout ref used by iOS CI.
- [ ] Android network CI/dependency-verification validators still pass.
- [ ] No URL/host/path/baseURL input-defense behavior is changed.

## Blocked by

None.
