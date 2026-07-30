# Android Cancel-Before-OkHttp-Enqueue Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Prevent externally cancelled calls from entering OkHttp's dispatcher when cancellation wins before enqueue.

**Architecture:** Pass the existing per-attempt `completionLock` into the enqueue helper. Keep `call.enqueue` under the transport-wide close/enqueue lock, but atomically perform the final completion check and enqueue under `completionLock`, the same lock already used by every completion claim.

**Tech Stack:** Kotlin, kotlinx.coroutines, OkHttp 4.12, kotlin.test, Gradle.

## Global Constraints

- Follow `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-12-android-cancel-before-okhttp-enqueue-design.md` exactly.
- Use strict red-green-refactor and capture a real Dispatcher RED before production edits.
- Preserve close/enqueue serialization, active-call cleanup, error mapping, and continuation exactly-once behavior.
- Do not add a second completion/enqueue state machine or public API.
- Work with existing dirty files and never revert unrelated changes.
- Do not stage or commit.

---

### Task 1: Linearize Completion Claim Against OkHttp Enqueue

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

**Interfaces:**
- Consumes: per-attempt `completionLock`, `completed`, `enqueueTransitionLock`, and `claimCompletion`.
- Produces: `enqueueCallIfOpen(call, callback, completed, completionLock, closeActiveCall)` with atomic final completion-check/enqueue arbitration.

- [x] **Step 1: Write the real Dispatcher cancellation-wins test**

Add a test beside the existing enqueue/close tests. Use a blocked single-thread executor, a real OkHttp dispatcher/client, `afterNewCall`, and `afterClosedCheckBeforeEnqueue`:

```kotlin
@Test
fun `cancellation after completion check never enters okhttp dispatcher`() = runTest {
    val releaseExecutor = CountDownLatch(1)
    val executorStarted = CountDownLatch(1)
    val executor = Executors.newSingleThreadExecutor()
    executor.execute {
        executorStarted.countDown()
        releaseExecutor.await(5, TimeUnit.SECONDS)
    }
    assertTrue(executorStarted.await(1, TimeUnit.SECONDS))

    val dispatcher = okhttp3.Dispatcher(executor)
    val client = OkHttpClient.Builder().dispatcher(dispatcher).build()
    val reachedGap = CountDownLatch(1)
    val releaseGap = CountDownLatch(1)
    val capturedCall = AtomicReference<okhttp3.Call?>()
    val transport = OkHttpNetworkTransport.testing(
        client = client,
        testingHooks = TestingHooks.testing(
            afterNewCall = { capturedCall.set(it) },
            afterClosedCheckBeforeEnqueue = {
                reachedGap.countDown()
                releaseGap.await(5, TimeUnit.SECONDS)
            }
        )
    )
    val request = async(Dispatchers.IO) {
        transport.execute(preparedRequest(uri = URI("http://127.0.0.1/cancel-before-enqueue")))
    }

    try {
        assertTrue(reachedGap.await(1, TimeUnit.SECONDS))
        request.cancel()
        withTimeout(1_000) {
            while (capturedCall.get()?.isCanceled() != true) yield()
        }
        releaseGap.countDown()
        assertFailsWith<CancellationException> { request.await() }

        val call = requireNotNull(capturedCall.get())
        assertFalse(call.isExecuted())
        assertEquals(0, dispatcher.queuedCallsCount())
        assertEquals(0, dispatcher.runningCallsCount())
        assertEquals(0, activeCallCount(transport))
    } finally {
        releaseGap.countDown()
        releaseExecutor.countDown()
        request.cancel()
        executor.shutdownNow()
        client.connectionPool.evictAll()
        transport.close()
    }
}
```

Add a test-only reflection helper that reads `activeCalls.size` after the request
has settled. Do not add a production accessor.

- [x] **Step 2: Run the focused test and verify RED**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.cancellation after completion check never enters okhttp dispatcher'
```

Expected: FAIL because the captured real call reports `isExecuted == true` and/or the dispatcher contains one running call after the cancelled call is enqueued.

- [x] **Step 3: Implement the lock-bound final check and enqueue**

Add `completionLock: Any` to `enqueueCallIfOpen`. Inside the existing
`enqueueTransitionLock`, after the final close check, replace direct enqueue with:

```kotlin
val didEnqueue = synchronized(completionLock) {
    if (completed.get()) {
        false
    } else {
        call.enqueue(callback)
        true
    }
}
if (!didEnqueue) {
    unregisterCall(call)
    return
}
```

Pass the per-attempt `completionLock` from `executeAttempt`. Update the existing
reflection test helper and its callers to pass an `Any()` completion lock. Keep
the early completed check and all close checks.

- [x] **Step 4: Add the enqueue-wins reverse regression**

Using the same blocked executor pattern, pause in `afterEnqueue`, cancel the
request after the hook confirms `Call.enqueue` occurred, and assert:

```kotlin
assertTrue(capturedCall.get()?.isExecuted() == true)
request.cancel()
withTimeout(1_000) {
    while (capturedCall.get()?.isCanceled() != true) yield()
}
```

Release the hook and assert the request finishes with `CancellationException`,
the active registry is empty, and dispatcher counts drain to zero after the
executor is released.

- [x] **Step 5: Run focused enqueue/close regressions**

Run the two new tests plus:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.OkHttpTransportTest.pre enqueue completion after call registration unregisters call before close drains active calls' \
  --tests 'com.mavio.network.OkHttpTransportTest.closing after call registration prevents enqueue' \
  --tests 'com.mavio.network.OkHttpTransportTest.closing after final closed check prevents enqueue' \
  --tests 'com.mavio.network.OkHttpTransportTest.enqueue setup exception is not reported as transport close cancellation' \
  --tests 'com.mavio.network.OkHttpTransportTest.coroutine cancellation cancels active call and does not emit final upload progress'
```

Expected: all selected tests PASS.

- [x] **Step 6: Run full module verification**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew :mavio-network:test :mavio-network:check
```

Expected: BUILD SUCCESSFUL.

- [x] **Step 7: Complete issue and self-review**

After independent review and fresh verification, update
`/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-12-android-cancel-before-okhttp-enqueue.md`
to `Status: complete` with RED/GREEN evidence. Run `git diff --check` in the
Android root and `mavio-network`. Do not stage or commit.
