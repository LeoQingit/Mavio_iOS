# Network Runtime Contract Fixtures

Status: complete
Label: complete

## Parent

2026-07-03 multi-agent dual-platform network runtime review.

## What to build

Add shared runtime fixtures for the reviewed behaviors that are currently guarded mostly by platform-local tests: upload progress, upload timeout profiles, and HTTP status failure classification with retained-body propagation.

## Acceptance criteria

- [x] Shared upload-progress fixture covers success, HTTP failure, decode failure, and cancellation.
- [x] Shared upload-timeout fixture covers standard/uploadOptimized/largeFile budgets and documents connectivity semantics.
- [x] Shared HTTP status failure-classification fixture covers retained/original bytes, truncation, and backend-shaped external errors.
- [x] Both iOS and Android fixture tests consume the same fixture files.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoaderTests --filter RuntimeContractFixtureTests`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew :mavio-network:test --tests 'com.mavio.network.ContractFixtureLoaderTest' --tests 'com.mavio.network.RuntimeContractFixtureTest'`

## Blocked by

None - completed after `2026-07-03-network-runtime-upload-progress-terminal.md`.
