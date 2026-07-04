# Fixture Fail-Hard And Failure Classifications

Status: ready-for-review

## What to build

Make shared fixture drivers fail on unknown enum-like values and assert upload-progress failure categories.

## Acceptance criteria

- [x] Header-policy unknown method/auth/task values fail the fixture driver.
- [x] Upload-progress unknown outcome values fail the fixture driver.
- [x] Upload-progress failed cases assert cancellation, HTTP failure, and decode failure categories.
- [x] Focused iOS and Android fixture tests pass.

## Blocked by

None - can start immediately.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter 'HeaderPolicyContractFixtureTests|RuntimeContractFixtureTests'`
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon :test --tests 'com.mavio.network.HeaderPolicyContractFixtureTest' --tests 'com.mavio.network.RuntimeContractFixtureTest' --rerun-tasks`
