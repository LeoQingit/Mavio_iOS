## What to build

Status: complete

Run final verification, read-only multi-agent review, and one non-recursive cross-repo pin refresh after round 3 remediation.

## Acceptance criteria

- [x] iOS package tests pass.
- [x] Swift backend smoke tests pass.
- [x] iOS CI validator passes.
- [x] Android network/app tests pass.
- [x] Android CI validator passes.
- [x] Read-only subagent review reports no unresolved P0/P1/P2 in implemented scope.
- [x] Cross-repo pins are refreshed once to latest substantive counterpart commits.

## Completion notes

- Verified iOS with `swift test --package-path Packages/MavioNetwork`, `swift test --package-path Tools/MavioBackendSmoke`, and `ruby Scripts/validate-network-ci-config.rb`.
- Verified Android with `./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks` and `bash Scripts/validate-network-ci-config.sh` using the Android Studio JBR.
- Added an Android CI validator release-gate probe after read-only review found the validator did not directly assert missing-base-URL fail-fast behavior.
- Refreshed iOS `.github/network-ci/android-ref.txt` to Android `e51a61dcd3611f047fb55b15b60261b32417a716`.
- Refreshed Android `.github/network-ci/ios-ref.txt` to iOS `fa107db9be3ee31f69350a04c038f3ddc5aa1cd5`.

## Blocked by

None - phase 1 through phase 4 are complete.
