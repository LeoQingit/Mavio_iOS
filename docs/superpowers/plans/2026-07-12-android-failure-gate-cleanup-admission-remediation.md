# Android Failure-Gate Cleanup Admission Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Make a terminal refresh-failure gate claim a durable handoff to Android app cleanup while preserving caller cancellation and session epoch/generation fencing.

**Architecture:** The network module keeps cancellation and lease validation before the gate claim linearization point but performs no fallible lease check after ownership is recorded. The app module shields only the built-in non-null gate cleanup path from claim through cleanup completion, then re-observes the original caller cancellation. Existing gate-null cleanup and custom auth-handler policies remain unchanged.

**Tech Stack:** Kotlin, kotlinx.coroutines, kotlin.test, Gradle.

## Global Constraints

- Follow `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-12-android-failure-gate-cleanup-admission-design.md` exactly.
- Use strict red-green-refactor: production code may change only after the new focused test fails for the expected reason.
- Preserve exactly-once gate reporting and existing epoch/generation fencing.
- Do not shield gate-null public cleanup or arbitrary custom auth handlers.
- Do not change retry classification, refresh policy, or terminal-invalidation policy.
- Work with existing dirty files; never revert unrelated user or agent changes.
- Do not stage or commit changes.

---

### Task 1: Make Gate Claim the Irrevocable Ownership Point

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

**Interfaces:**
- Consumes: `TokenRefreshFailureReportGate.claimReportIfNeeded(NetworkRequestEpochLease?)`.
- Produces: a claim that validates the lease before and under the gate lock, records `hasReported`, and cannot subsequently throw because the same lease retires after ownership was recorded.

- [x] **Step 1: Write the failing post-validation retirement test**

Add a test beside the existing gate lease tests:

```kotlin
@Test
fun `lease retiring after locked validation keeps claimed failure report owned`() {
    val gate = TokenRefreshFailureReportGate()
    val retiringLease = FailureReportTestLease(
        epoch = 7L,
        retireAfterSuccessfulChecks = 2
    )
    gate.bindSessionIfUnset(epoch = 7L, generation = 11L)

    assertTrue(gate.claimReportIfNeeded(retiringLease))
    assertTrue(gate.consumeSessionBindingIfMatches(epoch = 7L, generation = 11L))
}
```

- [x] **Step 2: Run the focused test and verify RED**

Run:

```bash
./gradlew :mavio-network:testDebugUnitTest \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.lease retiring after locked validation keeps claimed failure report owned'
```

Expected: FAIL with `CancellationException("Session epoch retired.")` from the post-claim `ensureActive()` call.

- [x] **Step 3: Remove only the fallible post-claim check**

Keep both pre-claim checks in `claimReportIfNeeded`: before acquiring the lock and immediately before writing `hasReported`. Remove the `requestEpochLease?.ensureActive()` executed after unlocking. Return the already-computed `claimed` result directly.

- [x] **Step 4: Verify GREEN and gate regressions**

Run the focused test again, then run:

```bash
./gradlew :mavio-network:testDebugUnitTest \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.failure report winner lease cannot be replaced while cleanup is paused' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.claimed failure report remains consumable after winner lease finishes' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.stale failure report lease does not consume ownership from active lease' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.lease retiring before locked claim validation does not consume ownership'
```

Expected: all selected tests PASS.

- [x] **Step 5: Self-review Task 1**

Confirm the diff changes no public API, leaves both pre-claim lease checks intact, and contains no unrelated formatting or refactor.

---

### Task 2: Make Built-In App Cleanup Admission Durable

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

**Interfaces:**
- Consumes: the irrevocably claimed non-null `TokenRefreshFailureReportGate` from Task 1.
- Produces: built-in cleanup that survives caller cancellation while waiting for session-transition/snapshot admission, preserves epoch/generation checks, and rethrows caller cancellation after cleanup.

- [x] **Step 1: Write the deterministic pre-admission cancellation test**

Import `com.mavio.network.auth.handleRefreshFailureIfNeeded` and add this test beside the existing terminal-invalidation shielding tests:

```kotlin
@OptIn(ExperimentalCoroutinesApi::class, MavioNetworkInternalApi::class)
@Test
fun `failure report winner cancelled while waiting for session transition still clears exactly once`() = runTest {
    val userStore = BlockingFirstSnapshotUserSessionStore(Token("expired-token"))
    val generation = userStore.sessionGeneration()
    val coordinator = AppAuthSessionCoordinator(userCore = userStore) {
        throw NetworkError.Unauthorized(ByteArray(0))
    }
    val staleGate = TokenRefreshFailureReportGate().apply {
        bindSessionIfUnset(epoch = 0L, generation = generation + 1)
    }
    val winnerGate = TokenRefreshFailureReportGate().apply {
        bindSessionIfUnset(epoch = 0L, generation = generation)
    }
    val transitionOwner = async { coordinator.handleRefreshFailure(staleGate) }
    var winner: Deferred<Unit>? = null

    try {
        userStore.firstSnapshotCaptured.await()
        winner = async { coordinator.handleRefreshFailureIfNeeded(winnerGate) }
        runCurrent()
        winner.cancel()
        runCurrent()

        userStore.releaseFirstSnapshot.complete(Unit)
        transitionOwner.await()
        assertFailsWith<CancellationException> { winner.await() }

        assertNull(userStore.currentToken())
        assertTrue(userStore.loginRequired())
        assertEquals(1, userStore.clearCallCount)
    } finally {
        userStore.releaseFirstSnapshot.complete(Unit)
        transitionOwner.cancelAndJoin()
        winner?.cancelAndJoin()
        coordinator.close()
    }
}
```

- [x] **Step 2: Run the focused test and verify RED**

Run:

```bash
./gradlew :mavio-app-networking:testDebugUnitTest \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.failure report winner cancelled while waiting for session transition still clears exactly once'
```

Expected: FAIL because the winner is removed from the cancellable mutex wait; the token remains installed, login is not required, or `clearCallCount` remains zero.

- [x] **Step 3: Shield only non-null gate cleanup**

Refactor `runRefreshFailureCleanup` into a small dispatcher plus one existing cleanup body:

```kotlin
private suspend fun runRefreshFailureCleanup(
    failureReportGate: TokenRefreshFailureReportGate?,
    requiredEpoch: Long?
) {
    if (failureReportGate == null) {
        runRefreshFailureCleanupBody(failureReportGate, requiredEpoch)
        currentCoroutineContext().ensureActive()
        return
    }

    val callerContext = currentCoroutineContext()
    withContext(NonCancellable) {
        runRefreshFailureCleanupBody(failureReportGate, requiredEpoch)
    }
    callerContext.ensureActive()
}
```

Move the existing mutex admission, snapshot arbitration, pending-clear registration, clear, and finalization into `runRefreshFailureCleanupBody` without changing their epoch/generation predicates. Remove the old trailing `ensureActive()` from the body so cancellation is re-observed only by the dispatcher.

- [x] **Step 4: Add and run stale-session fencing regression**

Extend `BlockingFirstSnapshotUserSessionStore` with a replacement-commit barrier:

```kotlin
val replacementCommitStarted = CompletableDeferred<Unit>()
val releaseReplacementCommit = CompletableDeferred<Unit>()

override suspend fun updateTokenIfSessionGeneration(
    token: Token,
    expectedGeneration: Long,
    isCommitAllowed: () -> Boolean
): Boolean {
    replacementCommitStarted.complete(Unit)
    releaseReplacementCommit.await()
    return super.updateTokenIfSessionGeneration(token, expectedGeneration, isCommitAllowed)
}
```

Add a regression that queues a replacement login ahead of the cancelled stale winner. It intentionally relies on the FIFO guarantee of kotlinx.coroutines `Mutex` 1.9.0, and uses barriers to prove the observed order:

```kotlin
@OptIn(ExperimentalCoroutinesApi::class, MavioNetworkInternalApi::class)
@Test
fun `cancelled stale failure report winner cannot clear replacement login`() = runTest {
    val userStore = BlockingFirstSnapshotUserSessionStore(Token("expired-token"))
    val oldGeneration = userStore.sessionGeneration()
    val coordinator = AppAuthSessionCoordinator(userCore = userStore) {
        throw NetworkError.Unauthorized(ByteArray(0))
    }
    val oldGate = TokenRefreshFailureReportGate().apply {
        bindSessionIfUnset(epoch = 0L, generation = oldGeneration)
    }
    val loginGeneration = coordinator.beginAuthSessionCommit()
    val replacementLease = coordinator.acquireRequestEpochLease()
    val blockerGate = TokenRefreshFailureReportGate().apply {
        bindSessionIfUnset(
            epoch = replacementLease.epoch,
            generation = loginGeneration + 1
        )
    }
    val transitionOwner = async { coordinator.handleRefreshFailure(blockerGate) }
    var replacement: Deferred<Boolean>? = null
    var winner: Deferred<Unit>? = null

    try {
        userStore.firstSnapshotCaptured.await()
        replacement = async {
            coordinator.commitAuthSession(jwt("replacement-token"), loginGeneration)
        }
        runCurrent()

        winner = async { coordinator.handleRefreshFailureIfNeeded(oldGate) }
        runCurrent()
        val replacementJob = checkNotNull(replacement)
        val winnerJob = checkNotNull(winner)
        assertFalse(oldGate.markReportedIfNeeded())

        winnerJob.cancel()
        runCurrent()
        assertFalse(winnerJob.isCompleted)

        userStore.releaseFirstSnapshot.complete(Unit)
        userStore.replacementCommitStarted.await()
        assertFalse(winnerJob.isCompleted)
        userStore.releaseReplacementCommit.complete(Unit)

        transitionOwner.await()
        assertTrue(replacementJob.await())
        assertFailsWith<CancellationException> { winnerJob.await() }

        replacementLease.ensureActive()
        assertEquals("replacement-token", userStore.currentToken()?.token)
        assertFalse(userStore.loginRequired())
        assertEquals(0, userStore.clearCallCount)
        assertTrue(oldGate.isBoundToSession(epoch = 0L, generation = oldGeneration))
    } finally {
        userStore.releaseFirstSnapshot.complete(Unit)
        userStore.releaseReplacementCommit.complete(Unit)
        transitionOwner.cancelAndJoin()
        replacement?.cancelAndJoin()
        winner?.cancelAndJoin()
        replacementLease.finish()
        coordinator.close()
    }
}
```

Run the two new focused app tests and the existing regressions:

```bash
./gradlew :mavio-app-networking:testDebugUnitTest \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.failure report winner cancelled while waiting for session transition still clears exactly once' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.cancelled stale failure report winner cannot clear replacement login' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.terminal invalidation shields cleanup but caller remains cancelled' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.retired refresh scope failure cleanup cannot invalidate new login' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.valid one shot cleanup retries after stale transition owner rejects'
```

Expected: all selected tests PASS.

- [x] **Step 5: Run module verification**

Run:

```bash
./gradlew :mavio-network:testDebugUnitTest :mavio-network:check \
  :mavio-app-networking:testDebugUnitTest :mavio-app-networking:check
```

Expected: BUILD SUCCESSFUL. If the two previously documented order-sensitive reentrant-close tests fail only in the full combined run, rerun each standalone and report the distinction; do not hide or modify unrelated failures.

- [x] **Step 6: Update issue status and self-review**

After verification and review are clean, update
`/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-12-android-failure-gate-pre-admission-cancellation.md`
to `Status: complete` and add concise red/green/verification evidence. Run `git diff --check` in both repositories. Do not stage or commit.
