Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Add an in-flight disk budget for replay-safe upload file snapshots on iOS and Android while preserving replay-safe upload semantics.

## Acceptance criteria

- [x] iOS enforces a default 2 GiB process-wide in-flight replay snapshot budget.
- [x] Android enforces the same default budget and error semantics.
- [x] Exceeding the budget fails fast with an explicit upload replay snapshot budget error.
- [x] Snapshot reservations are released on success, failure, cancellation, and cleanup.
- [x] Non-replay-safe uploads do not reserve snapshot budget.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadSnapshotBudgetRejectsConcurrentOverBudgetCapture` passed.
- `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadFile` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload snapshot budget rejects concurrent over budget capture'` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*upload*snapshot*'` passed.

## Blocked by

None - can start immediately.
