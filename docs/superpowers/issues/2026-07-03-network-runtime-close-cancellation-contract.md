# Network Runtime Close And Cancellation Contract

Status: complete
Label: complete

## Parent

2026-07-03 multi-agent dual-platform network runtime review.

## What to build

Lock `NetworkClient.close()` semantics for borrowed/shared owners on both platforms. Closing a borrowed client prevents new sends but does not over-close the shared owner; in-flight work must be cancelled by task/coroutine cancellation or by closing the owner.

## Acceptance criteria

- [x] iOS borrowed managed-session close behavior is covered by behavior tests or documented as process-lifetime shared wiring.
- [x] Android borrowed `NetworkSessionOwner` close behavior is covered by behavior tests.
- [x] Constructor comments/docs clearly state caller-owned shared owner semantics.
- [x] No shared owner over-close regression is introduced.

## Blocked by

None - can start immediately.

## Completion notes

- iOS already had behavior tests proving borrowed `ManagedURLSession` is not invalidated by `NetworkClient.close()` and send-after-close fails before touching the session; constructor docs now state that borrowed close rejects new sends but does not invalidate/cancel owner-owned work.
- Android now has behavior coverage for the public `NetworkClient(..., sessionOwner = owner)` path: closing a borrower twice rejects new sends and does not close the owner, while a fresh borrower using the same owner can still send.
- Android constructor docs now state that borrowed close does not cancel active calls owned by the shared owner.
- The Android test uses a serialized MockWebServer proxy helper because the public `NetworkSessionOwner` constructor owns the real OkHttp transport.

## Verification

- Android: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="$JAVA_HOME/bin:$PATH" ./gradlew test --rerun-tasks --tests 'com.mavio.network.NetworkPipelineTest.close leaves borrowed public session owner open and send after close skips transport'` passed.
- iOS: `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientBorrowedManagedSessionCloseDoesNotInvalidateExternalSession --filter NetworkPipelineTests/testNetworkClientSendAfterCloseFailsBeforeTouchingNetworkSession --filter NetworkPipelineTests/testNetworkClientOwnedManagedSessionCloseInvalidatesOnce` passed.
- Subagent spec re-review passed after excluding already-approved Task 1 upload-progress diff from Task 2 scope.
- Subagent code-quality review approved the Task 2 files; a minor global `ProxySelector` isolation concern was addressed with a coroutine `Mutex`.
