# Android OkHttp Dispatcher Body Lifetime Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use Subagent-Driven Development and TDD to implement this plan task-by-task. Complete one RED-GREEN cycle before starting the next.

**Goal:** Keep each Android response-body read inside its OkHttp asynchronous-call Dispatcher slot until collection or closure finishes, so configured global and per-host limits remain true runtime limits.

**Architecture:** Perform the existing synchronous `ResponseBodyCollector.collect` directly inside `Callback.onResponse`. Delete the independent response-body coroutine scope, supervisor job, per-attempt collection job, and dispatcher injection. Preserve the existing atomic completion funnel, response ownership, cancellation, close, redirects, body limits, and fatal-error behavior.

**Tech Stack:** Kotlin, kotlinx.coroutines, OkHttp, MockWebServer, JUnit, Gradle

---

## File Map

- Modify `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`: bind collection to `onResponse` and remove the secondary lifecycle.
- Modify `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`: add Dispatcher lifetime behavior tests and remove obsolete dispatcher-injection tests/helpers.
- Modify `mavio_ios/docs/superpowers/issues/2026-07-11-android-okhttp-dispatcher-body-lifetime.md`: record verification and completion.

Use this Java runtime for every Gradle command:

```bash
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
```

### Task 1: Make The Per-Host Slot Cover Body Collection

**Files:**
- Modify: `src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`

- [ ] **Step 1: Write one failing public-behavior test**

Add `dispatcher per host slot remains occupied until response body collection completes`. Configure a real `okhttp3.Dispatcher` with `maxRequests = 2` and `maxRequestsPerHost = 1`, then send two requests to one `MockWebServer` through the public `transport.execute` path.

Wrap only the first real response body with a file-private `PausingDelegateResponseBody`. Its first source read must signal `firstReadStarted` and wait on `releaseFirstRead`. The server dispatcher must signal when the second request reaches the server.

After the first read starts, launch the second request and assert within a short bounded probe that the server has received only one request and the second result is incomplete. Release the first read, then assert both requests complete and the second request reaches the server. Use latches/deferreds for transitions; do not use sleeps to orchestrate the body read.

- [ ] **Step 2: Run the focused test and prove RED**

```bash
./gradlew test \
  --tests 'com.mavio.network.OkHttpTransportTest.dispatcher per host slot remains occupied until response body collection completes' \
  --rerun-tasks
```

Expected: FAIL because current `onResponse` launches body collection elsewhere and returns, releasing the first Dispatcher slot before the body finishes.

- [ ] **Step 3: Implement the minimum GREEN change**

In `onResponse`, claim response ownership and invoke `ResponseBodyCollector.collect` synchronously. Feed success and failure through the existing `resumeSuccessfulAttempt` and `resumeResponseCollectionFailure` funnels. Never hold `lifecycleLock` or `enqueueTransitionLock` while reading.

Remove only machinery made obsolete by this boundary:

- `responseBodyCollectionScope` and its `SupervisorJob`.
- injected `responseBodyDispatcher` constructor/testing parameter.
- per-attempt response-body `Job` reference and cancellation hooks.
- the supervisor cancellation in `close()`.

Keep `call.cancel()` as the cancellation and close interrupt mechanism; keep `response.use` in `ResponseBodyCollector` as the ownership boundary.

- [ ] **Step 4: Run the focused test and prove GREEN**

Run the command from Step 2. Expected: PASS.

- [ ] **Step 5: Remove tests and helpers for the deleted implementation detail**

Delete `response body collection uses injected dispatcher`, `canceling before queued response body collection starts closes response`, `ThreadRecordingResponseBody`, `CloseRecordingResponseBody`, and `PausedCoroutineDispatcher`. Remove imports used only by them. Keep `Job`, which is still used by `OkHttpEpochLease`.

- [ ] **Step 6: Run body and terminal-path regressions**

```bash
./gradlew test \
  --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection' \
  --tests 'com.mavio.network.OkHttpTransportTest.fatal throwable during response body collection reaches caller' \
  --tests 'com.mavio.network.OkHttpTransportTest.call cancellation during response collection IOException is request failure without coroutine or close cancellation' \
  --rerun-tasks
```

Expected: PASS with cancellation, fatal propagation, and failure classification unchanged.

### Task 2: Prove Cancellation Releases A Queued Same-Host Call

**Files:**
- Modify: `src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Add the next behavior test**

Add `canceling blocked response collection releases dispatcher per host slot`. Make the first real response begin a body whose advertised `Content-Length` exceeds the bytes sent and whose socket remains open. Signal body-read entry, launch a second same-host request, and prove it remains queued. Cancel the first `execute` coroutine, assert it terminates with `CancellationException`, then assert the second request reaches the server and completes.

- [ ] **Step 2: Run the focused test**

```bash
./gradlew test \
  --tests 'com.mavio.network.OkHttpTransportTest.canceling blocked response collection releases dispatcher per host slot' \
  --rerun-tasks
```

Expected: PASS if `call.cancel()` interrupts the blocked Okio read and releases the Dispatcher slot. If RED exposes a real cancellation defect, make the smallest correction in the existing close/cancellation funnel and rerun.

- [ ] **Step 3: Run both Dispatcher behavior tests together**

```bash
./gradlew test \
  --tests 'com.mavio.network.OkHttpTransportTest.dispatcher per host slot remains occupied until response body collection completes' \
  --tests 'com.mavio.network.OkHttpTransportTest.canceling blocked response collection releases dispatcher per host slot' \
  --rerun-tasks
```

Expected: PASS.

### Task 3: Prove Transport Close Terminates A Blocked Body

**Files:**
- Modify: `src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Add the close behavior test**

Add `closing transport during blocked response collection terminates the call`. Begin a real incomplete response body, wait until collection is blocked, call `transport.close()`, and assert the awaiting operation terminates promptly with cancellation semantics. Finally assert the client's Dispatcher running and queued call counts drain to zero.

- [ ] **Step 2: Run the focused test**

```bash
./gradlew test \
  --tests 'com.mavio.network.OkHttpTransportTest.closing transport during blocked response collection terminates the call' \
  --rerun-tasks
```

Expected: PASS. Do not add another executor, semaphore policy, or transport-specific concurrency counter.

- [ ] **Step 3: Run all focused transport tests**

```bash
./gradlew test \
  --tests 'com.mavio.network.OkHttpTransportTest' \
  --rerun-tasks
```

Expected: PASS.

### Task 4: Mutation, Full Verification, And Reviews

**Files:**
- Modify: `docs/superpowers/issues/2026-07-11-android-okhttp-dispatcher-body-lifetime.md`

- [ ] **Step 1: Perform a launch-and-return mutation check**

Temporarily run the newly inline collection on a raw background thread and return from `onResponse`. Run the Task 1 focused test and require it to FAIL because the second request is admitted before `releaseFirstRead`. Revert only the mutation and rerun the test to GREEN. Do not commit the mutant.

- [ ] **Step 2: Run the Android core verification gate**

```bash
./gradlew test --rerun-tasks
../gradlew -p .. :mavio-network:check --rerun-tasks
```

Expected: PASS.

- [ ] **Step 3: Run specification review with a fresh subagent**

Verify every issue acceptance criterion against code and tests. Reject unrelated behavior or public API changes.

- [ ] **Step 4: Run code-quality review with a second fresh subagent**

Review response ownership, exactly-once continuation completion, lock discipline, cancellation/close races, fatal throwable handling, test determinism, and stale secondary-lifecycle code.

- [ ] **Step 5: Close the issue and commit**

Record RED/GREEN/mutation/full-suite evidence in the issue, mark all acceptance criteria complete, commit Android core changes, update the Android root gitlink if required, then commit the coordinating issue/plan changes in the iOS root. Do not push or change GitHub configuration in this task.
