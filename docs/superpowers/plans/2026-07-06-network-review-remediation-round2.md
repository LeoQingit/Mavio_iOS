# Network Review Remediation Round 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable runtime, parity, CI-script, test-quality, and documentation findings from the July 6 multi-agent network review.

**Architecture:** Apply narrow red/green slices that preserve the existing dual-platform network architecture and shared fixture strategy. Runtime fixes stay inside existing pipeline/session/logger internals; public API changes and remote repository policy decisions are recorded as backlog/HITL items rather than hidden in code.

**Tech Stack:** Swift/XCTest/SPM, Kotlin/JUnit/coroutines/Gradle, Bash/Ruby CI validators, local markdown issue tracker.

---

### Task 1: Bound Replay-Safe Upload File Snapshots

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] **Step 1: Add iOS oversized snapshot regression test**

Add an XCTest that builds a replay-safe `uploadFile` endpoint with a file larger than the internal replay snapshot limit, sends it through `NetworkClient`, and asserts `NetworkError.invalidRequest` before the transport records an upload attempt.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadFileSnapshotRejectsOversizedFileBeforeUpload
```

Expected before implementation: fail because the upload proceeds or fails for the wrong reason.

- [x] **Step 2: Add Android oversized snapshot regression test**

Add a JUnit test using the existing replay-safe upload-file test harness. The endpoint should fail before the fake transport sees the upload, with the same invalid-request semantics as iOS.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload file snapshot rejects oversized file before upload'
```

Expected before implementation: fail because the upload proceeds or fails for the wrong reason.

- [x] **Step 3: Implement internal snapshot byte limit on both platforms**

Add an internal constant named for replay snapshot maximum bytes in both pipelines. Check regular-file size before copy/hash. Throw existing invalid-request error text such as `Upload file exceeds replay snapshot limit.` and keep the limit internal.

- [x] **Step 4: Verify partial snapshot cleanup and marker creation**

Add tests that simulate marker creation/copy failure where practical and assert unmarked or partial snapshot directories are cleaned. iOS must check `createFile` result before copying. Android must retain its existing marker-failure fail-and-clean behavior.

- [x] **Step 5: Run targeted tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testReplaySafeUploadFileSnapshotRejectsOversizedFileBeforeUpload|NetworkPipelineTests/testReplaySafeUploadFileRetryUsesStableSnapshotWhenOriginalFileChanges|NetworkPipelineTests/testReplaySafeUploadFileFailsWhenSourceChangesDuringSnapshotCapture|NetworkPipelineTests/testReplaySafeUploadFilePreservesFileNotFoundWhenSourceDisappearsAfterCopy|NetworkPipelineTests/testReplaySafeUploadFileCleansStaleSnapshotDirectoriesBeforeCapture|NetworkPipelineTests/testReplaySafeUploadFileCleanupDoesNotDeleteUnmarkedDirectories'
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest'
```

Expected: all targeted tests pass.

### Task 2: Move iOS Upload Snapshot Work Off Caller Executor

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] **Step 1: Add cancellability/offload regression test**

Add a test hook around snapshot execution that records the thread or actor context and can suspend after copy. The test should start `client.send` from `MainActor`, cancel while snapshot hook is suspended, and assert cancellation is observed before upload starts.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeUploadFileSnapshotCanBeCancelledBeforeUpload
```

Expected before implementation: fail or hang because snapshot work is synchronous before the async cancellation path.

- [x] **Step 2: Make snapshot creation async**

Change `EndpointPipeline.send` to call an async snapshot creation function. Use a detached task or existing non-main execution mechanism to run copy/hash work away from the caller executor. Check `Task.checkCancellation()` before and after expensive file operations.

- [x] **Step 3: Run targeted iOS tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testReplaySafeUploadFileSnapshotRunsOffMainThread|NetworkPipelineTests/testReplaySafeUploadFileSnapshotCanBeCancelledBeforeUpload|NetworkPipelineTests/testReplaySafeUploadFileFailsWhenSourceChangesDuringSnapshotCapture'
```

Expected: cancellation and existing mutation guard pass.

### Task 3: Fix Android OkHttp Enqueue Failure Classification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [x] **Step 1: Add synchronous enqueue exception test**

Use `TestingHooks.afterRegisterBeforeEnqueue` or `afterClosedCheckBeforeEnqueue` to throw an ordinary `IllegalStateException("enqueue setup failed")`. Assert the public transport call throws `NetworkError.RequestFailed` or the expected mapped transport failure, not `CancellationException("Network transport is closed.")`.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.enqueue setup exception is not reported as transport close cancellation'
```

Expected before implementation: fail with cancellation.

- [x] **Step 2: Add fatal Error cleanup test**

Use a hook that throws a custom `Error`. Assert the `Error` escapes unchanged and the active call registry is empty after the attempt.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.fatal enqueue error unregisters active call before escaping'
```

Expected before implementation: fail because the active call remains registered until close.

- [x] **Step 3: Refactor enqueue cleanup**

In `enqueueCallIfOpen`, unregister the call on any thrown `Throwable`. For ordinary exceptions, rethrow the original and let the outer continuation mapping resume with that original error. For close-driven cancellation, preserve the existing cancellation behavior. Do not call `closeActiveCall()` for non-close setup exceptions.

- [x] **Step 4: Run transport tests**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest'
```

Expected: transport tests pass.

### Task 4: Make iOS Upload Progress Monotonic And Bounded

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] **Step 1: Add monotonic progress regression test**

Use an existing retry/replay upload test harness or a fake `NetworkSession` that emits `0.6`, retries, then emits `0.0` and `0.4`. Assert the user callback sees no decrease and still sees terminal `1.0` only after success.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadProgressRemainsMonotonicAcrossRetryAttempts
```

Expected before implementation: fail with decreasing values.

- [x] **Step 2: Add queued progress coalescing test**

Use a suspended `DispatchQueue` as `progressCallbackQueue`. Emit several non-terminal progress values. Resume the queue and assert the callback receives a bounded sequence, including the latest non-terminal value and terminal `1.0`, not every intermediate queued value.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testQueuedUploadProgressCoalescesPendingNonTerminalValues
```

Expected before implementation: fail because every value is queued.

- [x] **Step 3: Implement monotonic/coalesced relay**

Track last emitted non-terminal progress inside `NetworkProgressRelay`. Drop values less than or equal to the last emitted value. For queued non-terminal progress, maintain at most one pending block per relay and replace the pending value with the latest value while queued.

- [x] **Step 4: Run progress tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testUploadProgress|NetworkPipelineTests/testQueuedUploadProgress|RuntimeContractFixtureTests/testUploadProgress'
```

Expected: progress tests and fixtures pass.

### Task 5: Improve Android Decoding Diagnostics And App Logger Privacy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkLoggingTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkLogger.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [x] **Step 1: Add decoding diagnostic regression test**

Create a successful HTTP response with invalid JSON and a body containing sentinel strings such as `token=secret` and `coding.path.secret`. Assert emitted network event includes safe byte counts/status/category and does not include sentinel text.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkLoggingTest.decoding failure logs safe response metadata without body leakage'
```

Expected before implementation: fail because metadata is missing.

- [x] **Step 2: Implement safe decoding metadata**

When decode fails after a successful HTTP response, pass retained/original byte counts, truncation flag, status code, and decoding error type into the recorder. Keep raw body text, header values, full URLs, and exception messages out of event strings.

- [x] **Step 3: Add app logger privacy tests**

Add tests proving default production dependencies still use `NoopNetworkLogger`, and that `AppNetworkLogger` requires an explicit unsafe/debug opt-in before forwarding `event.toString()` to a plain sink.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest'
```

Expected before implementation: fail on the new opt-in requirement.

- [x] **Step 4: Implement privacy gate**

Keep default no-op behavior. Add a constructor parameter or factory that makes string sink logging explicit. Production dependencies must not instantiate a plain string logger by default.

- [x] **Step 5: Run logging tests**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkLoggingTest' :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest'
```

Expected: all logging tests pass.

### Task 6: Make HITL Release Gate Platform Skips Fail Closed

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [x] **Step 1: Add validator checks for release-gate skip rejection**

Extend the Ruby validator to require explicit text and behavior for rejecting `MAVIO_RELEASE_GATE=1` with `MAVIO_SKIP_IOS=1` or `MAVIO_SKIP_ANDROID=1`.

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected before implementation: fail because the new release-gate platform skip checks are missing.

- [x] **Step 2: Add script fail-closed checks**

In `run-cross-platform-network-tests.sh`, before preflight, reject:

```bash
MAVIO_RELEASE_GATE=1 MAVIO_SKIP_IOS=1
MAVIO_RELEASE_GATE=1 MAVIO_SKIP_ANDROID=1
```

Keep local non-release platform skips allowed.

- [x] **Step 3: Run validator**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: validator passes.

### Task 7: Replace Weak Test Source Audits With Behavior Coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`

- [x] **Step 1: Dedicated upload session invalidation behavior**

Add or strengthen an iOS behavior test that exercises the non-standard upload timeout path and observes dedicated session unregister/invalidation on success, failure, and cancellation. Remove or downgrade the regex-only defer assertion if behavior coverage fully replaces it.

- [x] **Step 2: Android decoder streaming guard**

Replace the exact string test with a stronger guard. Prefer behavior/measurement through a controlled decoder path. If full measurement is not practical, broaden the source audit to reject `decodeToString`, `String(data`, and helper-based full-string decoding in `ResponseDecoder.kt`.

- [x] **Step 3: Backend smoke cleanup behavior**

Add a fake backend/client behavior test proving `cleanupAfterFailure()` deletes a disposable account when a cleanup token exists even if verification did not complete. Keep source audit only if the tool architecture prevents invoking cleanup behavior directly.

- [x] **Step 4: Remove self-audits that only check test names**

Delete or replace tests that only assert regression test names exist, unless they can be converted to behavior checks.

- [x] **Step 5: Run affected tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
swift test --package-path Tools/MavioBackendSmoke
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.ResponseDecoderTest' --tests 'com.mavio.network.SourceContractAuditTest' :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest'
```

Expected: affected tests pass.

### Task 8: Documentation And Backlog Checklist

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-06-network-review-phase-9-final-verification.md`
- Modify/Create: local issues under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [x] **Step 1: Update current pin documentation**

Update current-state prose so it matches the then-current pin files. Final values are refreshed again in Task 9:

```text
iOS android-ref: see .github/network-ci/android-ref.txt
Android ios-ref: see Android .github/network-ci/ios-ref.txt
Pin-only commits do not force recursive pin chasing.
```

- [x] **Step 2: Create HITL checklist issues**

Create local issues for:

- Enable branch protection and required checks on the three `main` branches.
- Add standalone CI to `MavioNetworkAndroid` if direct PRs/pushes remain allowed.
- Decide production SPKI/certificate pinning policy.
- Decide public API naming/deprecation for unpinned external HTTPS constructors.
- Decide public `uploadData` payload limit semantics.

- [x] **Step 3: Run documentation checks**

Run:

```bash
rg -n "ca8af5f|Branch not protected|MavioNetworkAndroid.*workflow" docs/network-review docs/superpowers/issues
ruby Scripts/validate-network-ci-config.rb
```

Expected: stale SHA references are gone or explicitly historical; validator passes.

### Task 9: Final Verification And Review

**Files:**
- Update issue checkboxes and plan checkboxes.
- Commit by repository in dependency order.
- Update cross-repo pins to latest substantive commits where needed.

- [x] **Step 1: Run full local gates**

Run:

```bash
swift test --package-path Packages/MavioNetwork
ruby Scripts/validate-network-ci-config.rb
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: all pass.

- [x] **Step 2: Run multi-agent read-only review**

Dispatch focused read-only agents for:

- upload snapshot/progress runtime
- Android OkHttp/diagnostics/logger runtime
- HITL/CI scripts
- test quality
- cross-platform parity

Expected: no unresolved Critical/High findings in implemented scope.

- [x] **Step 3: Commit and pin**

Commit submodules first, then parent repositories. Refresh iOS `android-ref.txt` to the latest substantive Android root commit and Android `ios-ref.txt` to the latest iOS root commit. Avoid recursive pin-only chasing.
