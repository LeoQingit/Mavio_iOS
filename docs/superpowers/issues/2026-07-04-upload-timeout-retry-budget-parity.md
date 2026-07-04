Status: ready-for-review

## What to build

Make upload timeout profiles bound both the transport attempt and the retry logical budget on iOS and Android.

## Acceptance criteria

- [x] Replay-safe uploads with `.uploadOptimized`/`UploadOptimized` can retry within the upload profile budget even when the default client retry budget is exhausted.
- [x] Ordinary requests still use the client/session retry budget.
- [x] iOS and Android targeted tests cover the behavior.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testReplaySafeUploadTransientRetryUsesUploadTimeoutProfileResourceBudget'` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon :test --tests 'com.mavio.network.NetworkPipelineTest.upload transient retry uses upload timeout profile logical budget' --rerun-tasks` passed.

## Blocked by

None.
