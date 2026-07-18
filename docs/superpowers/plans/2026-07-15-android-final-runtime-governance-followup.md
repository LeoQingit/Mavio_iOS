# Android Final Runtime And Governance Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close all actionable P2 findings from the final six-agent review while preserving bounded resources, existing cancellation precedence, exact required-test governance, and reproducible Android release assembly.

**Architecture:** Keep logical progress ownership in the existing mailbox and add only the two missing arbitration reads. Replace synchronous saturation fallback with a separate two-worker/eight-queue fail-open lane. Keep governance fail-closed through exact source occurrence counts, exact required identities, and supported-host dependency metadata.

**Tech Stack:** Kotlin/JVM, kotlinx.coroutines, OkHttp, JUnit 5/Kotlin test, Gradle Kotlin DSL, Bash/Ruby REXML, Gradle dependency verification.

## Global Constraints

- No public API or iOS runtime source change.
- A caught fatal retains highest precedence; an already-selected progress fatal beats only later cancellation; cancellation-first inverse behavior remains unchanged.
- Terminal fallback uses exactly two daemon workers and an `ArrayBlockingQueue` of exactly eight tasks; no caller-runs, unbounded queue, per-request thread, or overflow waiter list.
- Fallback overload drops only terminal progress and must not fail a completed business response.
- Required-test identities are exact `className#displayName` pairs with no missing, extra, renamed, duplicated, or class-substituted entries.
- Supported AAPT2 classifiers are `osx` and `linux`; Windows remains out of scope.
- Every runtime behavior change follows witnessed RED, minimal GREEN, focused regression, required gate, full gate, and independent task review.
- Preserve every binding exclusion from `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`.

---

### Task 1: Preserve selected progress fatal across cancellation

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**

- Consumes: `UploadProgressMailbox.progressOwnerOrNull(): Throwable?` and current `fatalErrorOrNull()` normalization.
- Produces: `MonotonicUploadProgress.selectedProgressFatalOrNull(): Error?`; required identity count `71`.

- [x] Add exact test `NetworkPipelineTest.progress fatal selected before retry sleep cancellation owns send exactly once`. Block the retry sleeper, wait until the callback fatal has entered `LogicalSendOwner.Progress`, cancel the caller, and assert the caught object is the same fatal, uncaught count is zero, and no second attempt starts.
- [x] Add exact test `OkHttpTransportTest.progress fatal selected before attempt quiescence cancellation owns transport exactly once`. Reserve the transport continuation with the progress fatal, block quiescence, cancel the caller, and assert exact fatal identity plus zero uncaught delivery.
- [x] Run only those two tests with `--rerun-tasks`; record RED as cancellation replacing the fatal in both cases. Run existing cancellation-first inverse tests in the same command and require them to stay GREEN.
- [x] Add this narrow mailbox projection to `MonotonicUploadProgress`:

```kotlin
fun selectedProgressFatalOrNull(): Error? {
    return mailbox?.progressOwnerOrNull()?.fatalErrorOrNull()
}
```

- [x] In both outer send catch funnels, keep a directly caught fatal first, then the selected progress fatal, then caught/ambient cancellation, then ordinary arbitration:

```kotlin
val selectedError = error.fatalErrorOrNull()
    ?: progressReporter.selectedProgressFatalOrNull()
    ?: error.networkCancellationExceptionOrNull()
    ?: try {
        currentCoroutineContext().ensureActive()
        progressReporter.selectOrdinaryFailure(error)
    } catch (cancellation: CancellationException) {
        progressReporter.selectedProgressFatalOrNull() ?: cancellation
    }
```

- [x] In `OkHttpNetworkTransport`, build the existing identity-deduplicating `lateFailureOwner` before the quiescence catch. If `selectedFatal != null`, discard both progress sources through that owner and throw `selectedFatal`; otherwise retain the current cancellation path without reporting a nonexistent primary fatal.
- [x] Run the two new tests and all adjacent progress ownership, retry-sleep, epoch-cancellation, and publication tests; record GREEN and exact test counts.
- [x] Add the two exact display names to `requiredNetworkTests` and `ExpectedRequiredTestGroups`; change `ExpectedRequiredIdentityCount` from `69` to `71`. Run `NetworkGradleSmokeTest` and `requiredNetworkTests`.
- [x] Run `git diff --check`, commit the nested module with `fix: preserve selected progress fatal`, generate a review package from the task base/head, and require an independent reviewer to approve both spec compliance and code quality.

### Task 2: Bound terminal fallback outside transport execution

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify only if the real harness needs a transport hook: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-12-android-progress-saturation-policy.md`

**Interfaces:**

- Consumes: existing `terminalFallbackRequired` admission and `emitTerminalAndAwait()` success boundary.
- Produces: private `UploadProgressTerminalFallbackExecutor` with `WorkerCount = 2`, `QueueCapacity = 8`, and non-blocking `dispatch`; required identity count `73`.

- [x] Add exact test `NetworkPipelineTest.unconfined saturated terminal fallback releases OkHttp callback slot`. Saturate both normal progress workers, launch five successful same-host uploads from `Dispatchers.Unconfined`, block their accepted terminal callbacks, and prove a sixth same-host request starts and completes before those callbacks are released.
- [x] Add exact test `NetworkPipelineTest.terminal fallback overload drops progress without failing successful send`. Occupy both fallback workers and all eight queue slots, start the eleventh fallback, and assert its decoded response succeeds, its terminal observer is not invoked, active workers remain `2`, and queued work never exceeds `8`.
- [x] Run both tests with `--rerun-tasks`; record RED as inline OkHttp-thread callback execution and missing bounded-overload behavior.
- [x] Add a private executor with no caller-runs path:

```kotlin
private object UploadProgressTerminalFallbackExecutor {
    private const val WorkerCount = 2
    private const val QueueCapacity = 8
    private val threadNumber = AtomicInteger()
    private val executor = ThreadPoolExecutor(
        WorkerCount,
        WorkerCount,
        0L,
        TimeUnit.MILLISECONDS,
        ArrayBlockingQueue(QueueCapacity),
        ThreadFactory { task ->
            Thread(
                task,
                "mavio-upload-progress-fallback-${threadNumber.incrementAndGet()}"
            ).apply { isDaemon = true }
        },
        ThreadPoolExecutor.AbortPolicy()
    )

    fun dispatch(task: Runnable): Boolean = try {
        executor.execute(task)
        true
    } catch (_: RejectedExecutionException) {
        false
    }
}
```

- [x] Replace direct `fallbackObserver(1.0)` with a non-cancellable suspending handoff whose accepted runnable invokes the observer and resumes with the existing fatal/cancellation normalization. On `dispatch == false`, clear the retained observer and return success without invoking user code or storing overflow work.
- [x] Add only internal deterministic state/idle hooks needed to prove two active workers, queue size at most eight, accepted callback completion, and no leaked observer reference. Do not expose a production API or add a second overflow structure.
- [x] Run the new tests plus all existing progress saturation, callback blocking, cancellation, terminal fatal, retry, and executor-idle controls; record GREEN.
- [x] Add both exact names to the live/independent required maps and change the expected count from `71` to `73`; run smoke and required gates.
- [x] Update the Android contract and historical decision issue: terminal `1.0` is exact when normal or bounded fallback admission succeeds, and best-effort only when both fallback workers plus all eight slots are occupied.
- [x] Run `git diff --check`, commit the nested module with `fix: bound terminal progress fallback`, commit the matching iOS issue documentation separately, generate review packages, and require independent runtime plus contract review approval.

### Task 3: Make the state-waiter marker mutation-discriminating

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**

- Consumes: `String.exactOccurrenceCount(...)` and exact `resumeStateWaiter(` block extraction.
- Produces: exact one-resume source guard; required identity count remains `73`.

- [x] Extract the existing marker assertion into `assertStableSingleStateWaiterResume(source)` while preserving its current `assertTrue(resumeBlock.contains("continuation.resume(Unit)"))` behavior.
- [x] In the existing required test, first validate production source, then create a mutated copy that duplicates `continuation.resume(Unit)` inside the singular helper and assert `assertStableSingleStateWaiterResume(mutated)` fails. Run the test and record RED because the old containment assertion accepts the duplicate.
- [x] Replace only the helper's containment assertion with this exact-count implementation and record GREEN:

```kotlin
private fun assertStableSingleStateWaiterResume(source: String) {
    val resumeBlock = source.blockStartingAt("private fun resumeStateWaiter(")
    assertEquals(1, resumeBlock.exactOccurrenceCount("continuation.resume(Unit)"))
    assertFalse(resumeBlock.contains("completeResume"))
    assertFalse(resumeBlock.contains("RejectedExecutionException"))
}
```

- [x] Confirm replacing, removing, or duplicating the resume call each fails while the unmodified helper passes.
- [x] Run the complete `NetworkGradleSmokeTest`, `requiredNetworkTests` (`73/73`), and full network `check`.
- [x] Run `git diff --check`, commit the nested module with `test: make progress resume marker exact`, generate a review package, and require the original governance reviewer to approve the mutation discrimination.

### Task 4: Verify supported-host AAPT2 artifacts

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/gradle/verification-metadata.xml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

**Interfaces:**

- Consumes: Ruby REXML component/artifact parsing in `assert_metadata`.
- Produces: conditional supported-classifier validation for `com.android.tools.build:aapt2:9.2.1-15009934`; Linux SHA-256 `755f6727fb3f4cce5e319eac0f3618ed4b36b49a46d4bb2cbb6fa8e9175a54d6`.

- [x] Add a validator test fixture containing the AAPT2 component with only `aapt2-9.2.1-15009934-osx.jar`; assert failure text names the missing Linux artifact. Run the validator tests and record RED.
- [x] Add a second fixture with both exact artifact names and valid 64-hex checksums; assert it passes. Keep fixtures without an AAPT2 component unaffected.
- [x] Extend the REXML validation: when the parent metadata contains the exact AAPT2 component, collect its artifact names and require both `aapt2-9.2.1-15009934-osx.jar` and `aapt2-9.2.1-15009934-linux.jar`, each with a direct `sha256` child.
- [x] Add this exact production metadata entry:

```xml
<artifact name="aapt2-9.2.1-15009934-linux.jar">
   <sha256 value="755f6727fb3f4cce5e319eac0f3618ed4b36b49a46d4bb2cbb6fa8e9175a54d6" origin="Verified from two official Google Maven URLs"/>
</artifact>
```

- [x] Download the Linux jar independently from `https://dl.google.com/dl/android/maven2/com/android/tools/build/aapt2/9.2.1-15009934/aapt2-9.2.1-15009934-linux.jar` and `https://maven.google.com/com/android/tools/build/aapt2/9.2.1-15009934/aapt2-9.2.1-15009934-linux.jar`; require both files to be `2347854` bytes and both SHA-256 values to equal the fixed value above.
- [x] Run `bash Scripts/validate-gradle-dependency-verification-tests.sh`, `bash Scripts/validate-gradle-dependency-verification.sh`, and strict macOS `:mavio-android-test-host:assembleRelease --rerun-tasks`.
- [x] If Docker or another actual Linux process is locally available, run strict release assembly there from clean caches. Otherwise record only checksum/validator evidence and do not claim Linux assembly.
- [x] Run `git diff --check`, commit the Android parent with `build: verify Linux AAPT2 artifact`, generate a review package, and require the original supply-chain reviewer to approve.

### Task 5: Integrate, verify, review, and close

**Files:**

- Modify gitlink: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-15-android-progress-fatal-late-cancellation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-15-android-terminal-progress-fallback-overload.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-15-android-required-resume-marker-exactness.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-15-android-linux-aapt2-verification.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-14-network-runtime-audit-integration.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/plans/2026-07-14-android-progress-ownership-and-required-gate.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/progress.md`

**Interfaces:**

- Consumes: final reviewed nested Android head and parent supply-chain head.
- Produces: parent gitlink pinned to the final nested head, clean repositories, completed issue records, and final review evidence.

- [x] Resolve the post-gate raw-progress fatal timing-test race without changing
  production behavior (`ddd8010..3780d01`), pass mutation RED plus nested gates,
  obtain two `0/0/0` reviews, and advance parent gitlink in `967725f`.
- [x] Advance and commit the Android parent gitlink only after Tasks 1-3 are final-review clean. Verify `git ls-tree HEAD mavio-network` equals the checked-out nested `HEAD`.
- [x] From the nested module, run focused new regressions, `test --rerun-tasks`, `requiredNetworkTests`, `check`, coverage verification, strict external iOS fixtures, and record XML counts including the one existing real-backend skip.
- [x] From the Android parent, run app required/full/check gates and strict `:mavio-android-test-host:assembleRelease --rerun-tasks`.
- [x] Create a disposable clean parent checkout at the committed head, initialize the recorded submodule, prove it resolves the final nested SHA, and run the parent required/check/release gates there. Remove the disposable checkout only after clean status is recorded.
- [x] Rerun iOS package and dedicated-simulator network gates to prove shared fixtures and observable parity remain unchanged; report environment boot failures separately from assertion failures.
- [ ] Dispatch at least four read-only final reviewers: runtime ownership, transport/resources, exact governance/supply chain, and cross-platform parity. Resolve every Critical/Important finding through a new RED/GREEN/re-review loop.
- [ ] Mark all five tasks and all four follow-up issues complete with commit/test evidence. Close the 2026-07-14 integration issue only after final reviewers approve.
- [ ] Commit iOS issue/plan/progress closure, run `git diff --check` and clean-status checks in all four repositories, remove only verified generated temporary worktrees, and do not push unless the user asks.
