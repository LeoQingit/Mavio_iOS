# Client Close Upload Session Cancellation

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 multi-agent network runtime parity review.

## What to build

Make `NetworkClient.close()` cancel all in-flight work owned by that client, including iOS dedicated upload timeout sessions, and verify Android upload timeout calls have the same close semantics.

## Acceptance criteria

- [x] iOS `NetworkClient.close()` cancels an active dedicated upload timeout session.
- [x] iOS normal dedicated upload completion still unregisters and finishes the temporary session.
- [x] iOS close remains idempotent and continues to invalidate the primary owned session.
- [x] Android upload timeout profile calls are cancelled by client close with no production change if existing transport ownership already provides the behavior.
- [x] Focused and full package tests pass on both sides.

## Design

`docs/superpowers/plans/2026-07-01-client-close-upload-session-cancellation.md`

## Blocked by

None.

## Completion notes

- iOS `NetworkClientLifecycle` now tracks active dedicated upload `ManagedURLSession` instances and invalidates them from `close()`.
- iOS `EndpointPipeline` registers dedicated upload sessions immediately after creation and unregisters them in `defer` before `finishTasksAndInvalidate()`.
- Android was investigated and already uses one `OkHttpNetworkTransport` active-call registry for upload timeout calls; a regression test now locks that behavior.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsDedicatedUploadTimeoutSession` hung before implementation because close did not cancel the dedicated upload session.
- GREEN focused iOS: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientCloseCancelsDedicatedUploadTimeoutSession`
- GREEN focused Android: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.closing real client cancels active upload timeout profile calls'`
- GREEN iOS package: `swift test --package-path Packages/MavioNetwork --quiet`
- GREEN Android package: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --rerun-tasks`
