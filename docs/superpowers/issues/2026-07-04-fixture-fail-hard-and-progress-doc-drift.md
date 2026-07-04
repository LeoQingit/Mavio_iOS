Status: ready-for-review

## What to build

Harden shared fixture test signal and correct upload-progress documentation drift.

## Acceptance criteria

- [x] iOS query/header fixture tests fail on unknown destinations instead of skipping.
- [x] Android upload-progress contract text says terminal `1.0` is emitted after endpoint decode success, not merely response collection.
- [x] Targeted iOS and Android fixture tests pass.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter 'QueryEncodingContractFixtureTests|HeaderPolicyContractFixtureTests'` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon :test --tests 'com.mavio.network.RuntimeContractFixtureTest' --tests 'com.mavio.network.HeaderPolicyContractFixtureTest' --rerun-tasks` passed.

## Blocked by

None.
