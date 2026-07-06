## What to build

Run final verification, multi-agent read-only review, commits, and cross-repo pin synchronization for round 2 remediation.

## Acceptance criteria

- [ ] `swift test --package-path Packages/MavioNetwork` passes.
- [ ] iOS `ruby Scripts/validate-network-ci-config.rb` passes.
- [ ] Android `./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks` passes.
- [ ] Android `bash Scripts/validate-network-ci-config.sh` passes.
- [ ] Read-only subagent review reports no unresolved Critical/High findings in implemented scope.
- [ ] Parent repos point at updated submodule commits.
- [ ] Cross-repo pins are refreshed to latest substantive counterpart commits without recursive pin-only chasing.

## Blocked by

- `2026-07-06-round2-phase-1-upload-snapshot-bounds.md`
- `2026-07-06-round2-phase-2-ios-upload-snapshot-offload.md`
- `2026-07-06-round2-phase-3-android-okhttp-enqueue-classification.md`
- `2026-07-06-round2-phase-4-ios-upload-progress.md`
- `2026-07-06-round2-phase-5-android-diagnostics-logger.md`
- `2026-07-06-round2-phase-6-hitl-release-gate-skip.md`
- `2026-07-06-round2-phase-7-test-quality.md`
- `2026-07-06-round2-phase-8-docs-backlog.md`
