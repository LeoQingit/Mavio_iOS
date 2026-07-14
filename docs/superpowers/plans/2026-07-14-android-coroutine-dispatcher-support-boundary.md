# Android Coroutine Dispatcher Support Boundary Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove Mavio's unsafe partial retry of rejected continuation publication while proving the supported closed-standard-dispatcher behavior remains terminal and leak-free.

**Architecture:** Keep existing continuation reservation and completion-owner arbitration, but publish each reserved result once. Let kotlinx-coroutines own closed `Executor.asCoroutineDispatcher()` fallback; declare arbitrary dispatchers that throw from `dispatch()` unsupported. Use platform-local behavioral tests plus source-policy sentinels and the existing required-test gate.

**Tech Stack:** Kotlin/JVM 17, kotlinx-coroutines 1.9.0, OkHttp 4.12, MockWebServer, kotlin.test, Gradle.

## Global Constraints

- No public API signature changes.
- No new thread, executor, queue, dependency, background retry owner, or retained continuation token.
- Preserve transport exactly-once arbitration, cancellation cleanup, fatal reporting, response ownership, and upload terminal-progress semantics.
- Standard closed-executor behavior is owned by kotlinx-coroutines 1.9.0.
- Arbitrary custom dispatchers whose `dispatch()` throws are unsupported and receive no terminal-delivery guarantee.
- Do not touch any binding project exclusion.

---

### Task 1: Make OkHttp continuation publication single-attempt

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**
- Consumes: existing `tryResume`, `tryResumeWithException`, completion-owner arbitration, and `reportUncaughtFatal(Error)`.
- Produces: one `completeResume(token)` attempt per reserved transport result and two closed-standard-executor regressions.

- [ ] **Step 1: Write the failing policy test and supported-dispatcher tests**

Add this policy test to `NetworkGradleSmokeTest`:

```kotlin
@Test
fun `transport publication does not manually retry rejected caller dispatcher`() {
    val source = sourceText(
        "mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt"
    )

    assertFalse(source.contains("if (error is RejectedExecutionException)"))
    assertFalse(source.contains("recoveryError"))
}
```

Import `kotlin.test.assertFalse`. Replace the two custom one-rejection tests in
`OkHttpTransportTest` with the deterministic closed-executor success/failure
tests from `.superpowers/sdd/validation-double-dispatch-rejection.md`, using the
exact names:

```kotlin
fun `closed executor dispatcher cancels successful publication through coroutine fallback`()
fun `closed executor dispatcher delivers failed publication through coroutine fallback`()
```

Each test must start the request with `CoroutineStart.UNDISPATCHED`, close the
standard executor dispatcher while the response/failure is gated, and assert
completion within one second. Success must throw `CancellationException`;
failure must remain `NetworkError.RequestFailed` with an `IOException` cause.

- [ ] **Step 2: Run RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkGradleSmokeTest.transport publication does not manually retry rejected caller dispatcher' --rerun-tasks
```

Expected: FAIL because the transport still contains the manual
`RejectedExecutionException` retry.

- [ ] **Step 3: Remove the manual transport retry**

Remove the `RejectedExecutionException` import and replace the failure
publication catch with a fatal-only catch:

```kotlin
try {
    continuation.completeResume(resumeToken)
} catch (error: Error) {
    reportUncaughtFatal(error)
}
```

In successful publication, when `resumeToken` is non-null, preserve fatal
reporting but rethrow non-fatal dispatcher/configuration failures instead of
retrying or mapping them:

```kotlin
resumeToken?.let {
    if (error is Error) {
        reportUncaughtFatal(error)
        return
    }
    throw error
}
```

Leave pre-reservation failure mapping and all completion-owner transitions
unchanged.

- [ ] **Step 4: Run GREEN and focused transport regressions**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkGradleSmokeTest.transport publication does not manually retry rejected caller dispatcher' --tests 'com.mavio.network.OkHttpTransportTest.closed executor dispatcher cancels successful publication through coroutine fallback' --tests 'com.mavio.network.OkHttpTransportTest.closed executor dispatcher delivers failed publication through coroutine fallback' --tests 'com.mavio.network.OkHttpTransportTest.successful publication fatal dispatch is attempted once while suspended' --tests 'com.mavio.network.OkHttpTransportTest.failed publication fatal dispatch is attempted once while suspended' --rerun-tasks
```

Expected: BUILD SUCCESSFUL, five selected tests, no failures.

- [ ] **Step 5: Commit**

```bash
git add src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt
git commit -m "fix: define transport dispatcher publication boundary"
```

### Task 2: Make upload state-waiter publication single-attempt

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**
- Consumes: `CancellableContinuation<Unit>` state waiters and existing `kotlin.coroutines.resume` import.
- Produces: stable single-resume waiter publication and a closed-standard-executor terminal-progress regression.

- [ ] **Step 1: Write the failing policy test and mailbox regression**

Add to `NetworkGradleSmokeTest`:

```kotlin
@Test
fun `upload state waiter uses stable single resume`() {
    val source = sourceText(
        "mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt"
    )
    val resumeBlock = source.blockStartingAt("private fun resumeStateWaiter")

    assertTrue(resumeBlock.contains("continuation.resume(Unit)"))
    assertFalse(resumeBlock.contains("completeResume"))
    assertFalse(resumeBlock.contains("RejectedExecutionException"))
}
```

Replace the custom rejecting-dispatcher mailbox test with the exact closed
executor test from `.superpowers/sdd/validation-double-dispatch-rejection.md`:

```kotlin
fun `closed executor dispatcher completes terminal mailbox waiter through coroutine fallback`()
```

It must gate the `0.0` observer, close a standard executor dispatcher while
`emitTerminalAfterSuccessCommit` is suspended, then assert terminal `1.0`,
waiter `CancellationException`, no uncaught error, and executor idle.

- [ ] **Step 2: Run RED**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkGradleSmokeTest.upload state waiter uses stable single resume' --rerun-tasks
```

Expected: FAIL because `resumeStateWaiter` still uses `tryResume` /
`completeResume` and retries rejection.

- [ ] **Step 3: Use one stable waiter resume**

Delete the `InternalCoroutinesApi` import and opt-in, then implement:

```kotlin
private fun resumeStateWaiter(continuation: CancellableContinuation<Unit>) {
    continuation.resume(Unit) { _, _, _ -> }
}
```

Keep the `RejectedExecutionException` import used by the bounded shared upload
executor; do not change executor saturation behavior.

- [ ] **Step 4: Run GREEN and mailbox regressions**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkGradleSmokeTest.upload state waiter uses stable single resume' --tests 'com.mavio.network.NetworkPipelineTest.closed executor dispatcher completes terminal mailbox waiter through coroutine fallback' --rerun-tasks
```

Expected: BUILD SUCCESSFUL, two selected tests, no failures or uncaught rejection.

- [ ] **Step 5: Commit**

```bash
git add src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt
git commit -m "fix: define upload waiter dispatcher boundary"
```

### Task 3: Make the boundary mandatory and documented

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

**Interfaces:**
- Consumes: the five exact regression names produced by Tasks 1 and 2.
- Produces: required-test enforcement and the public Android integration support statement.

- [ ] **Step 1: Update required-test ownership**

Replace the two retired custom-rejection display names in
`requiredNetworkTests` with:

```kotlin
"closed executor dispatcher cancels successful publication through coroutine fallback()",
"closed executor dispatcher delivers failed publication through coroutine fallback()"
```

Add the mailbox regression to `NetworkPipelineTest`, and add a
`NetworkGradleSmokeTest` entry containing:

```kotlin
"network check owns required runtime regression tests()",
"transport publication does not manually retry rejected caller dispatcher()",
"upload state waiter uses stable single resume()"
```

Update `requiredDisplayNames` to require all five new behavior/policy names and
remove both retired custom-rejection names.

- [ ] **Step 2: Document the contract**

Add this bullet under Android intentional platform differences:

```markdown
- Android suspending APIs support standard coroutine dispatchers, including the kotlinx-coroutines behavior of a closed `Executor.asCoroutineDispatcher()` adapter. A custom dispatcher whose `dispatch()` implementation throws is an unsupported caller configuration: Mavio neither retries a reserved continuation token nor guarantees terminal delivery for that dispatcher.
```

- [ ] **Step 3: Run required gates**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew --no-daemon :mavio-network:requiredNetworkTests :mavio-network:check --rerun-tasks
```

Expected: BUILD SUCCESSFUL; all five new regressions are observed by the
required listener and the full network check passes.

- [ ] **Step 4: Commit both repositories**

From the nested network repository:

```bash
git add build.gradle.kts src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt
git commit -m "test: require dispatcher support regressions"
```

From the Android parent repository:

```bash
git add docs/android-network-contract.md mavio-network
git commit -m "docs: define Android dispatcher support boundary"
```

### Task 4: Independent review and integration verification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-14-android-coroutine-dispatcher-support-boundary.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/progress.md`

**Interfaces:**
- Consumes: commits and reports from Tasks 1-3.
- Produces: reviewed, closed issue with full-gate evidence.

- [ ] **Step 1: Review each task diff**

Generate task review packages from each recorded base commit, dispatch fresh
reviewers, and resolve every Critical or Important finding before proceeding.

- [ ] **Step 2: Run integration verification**

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew --no-daemon :mavio-network:requiredNetworkTests :mavio-network:check :mavio-app-networking:requiredAppNetworkingTests :mavio-app-networking:check --rerun-tasks
```

Expected: BUILD SUCCESSFUL, with no failed or silently skipped required tests.

- [ ] **Step 3: Close the issue and update durable progress**

Set the issue status to `complete`, check every acceptance criterion, and record
the commit range plus clean final-review verdict in `.superpowers/sdd/progress.md`.

- [ ] **Step 4: Commit closure metadata**

```bash
git add docs/superpowers/issues/2026-07-14-android-coroutine-dispatcher-support-boundary.md
git commit -m "docs: close Android dispatcher support remediation"
```
