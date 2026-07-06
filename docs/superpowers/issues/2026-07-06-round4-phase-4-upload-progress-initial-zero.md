## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: complete
Label: complete

Close the upload-progress contract gap by proving or implementing iOS production-path initial `0.0` progress behavior so the shared fixture is not only protected by a fake session path.

## Acceptance criteria

- [x] iOS has a production-path upload progress test that asserts initial `0.0`.
- [x] If production code changes are needed, cancellation/failure paths still do not emit terminal `1.0`.
- [x] iOS upload progress fixture tests and Android runtime contract fixture tests pass.
- [x] Any platform difference is documented only if the preferred production-path contract is not viable.

## Completion notes

- Added `NetworkPipelineTests.testURLSessionUploadWithProgressStartsAtZero` in `Packages/MavioNetwork`.
- The new production-path test passed immediately; no runtime code change was needed because `URLSessionNetworkSession.collectUploadResponse` already reports initial zero before task registration/start.
- MavioNetwork commit: `d712dfc`.
- Verified:
  - `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadWithProgressStartsAtZero`
  - `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSessionUploadWithProgressStartsAtZero|RuntimeContractFixtureTests/testUploadProgressMatchesSharedFixtures|RuntimeContractFixtureTests/testUploadProgressClampFixtureMatchesProductionReporter'`
  - `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.RuntimeContractFixtureTest'`

## Blocked by

- `2026-07-06-round4-phase-2-ios-app-owned-session-ownership.md`
