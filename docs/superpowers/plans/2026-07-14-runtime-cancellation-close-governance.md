# Runtime Cancellation, Close, And Gate Governance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the two confirmed public runtime races and make the related Android/iOS regression gates fail closed without expanding the framework API.

**Architecture:** Keep every change at the existing ownership boundary: iOS terminal publication, Android coordinated auth loading, Android event recording, the test-only progress executor, and existing required-test registries. Preserve the current Android direct-owner close-wins teardown contract with tests and documentation rather than a new synchronization state machine.

**Tech Stack:** Swift 6 / XCTest / SwiftPM, Kotlin / coroutines / JUnit / Gradle, Bash, Ruby.

## Global Constraints

- Do not modify URL/host/path/baseURL input defense.
- Do not add arbitrary hard wall-clock deadlines to callbacks, refresh, or decoding.
- Do not change JSON replay encoding, Gemini memory caps, TLS pinning, error-body retention, or previously deferred privacy surfaces.
- Keep public APIs unchanged; test-only hooks must remain internal.
- Work with the current dirty trees and never revert pre-existing edits.

---

### Task 1: Android Coordinated Refresh Load Close Fence

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

**Interfaces:**
- Consumes: `AuthSessionRefreshCallbacks`, `CancellationException`, `NonCancellable`, `fatalErrorOrNull()`.
- Produces: unchanged `AuthSessionRefreshLoading.loadRefreshedSession()` behavior with close fencing.

- [ ] Add `closed coordinated auth session rejects public refresh load before callback`; run it and confirm the callback currently runs or returns a token.
- [ ] Add `closing coordinated auth session during public refresh load discards result exactly once`; run it and confirm the current result escapes without discard.
- [ ] Implement the minimal pre/post close fence:

```kotlin
ensureOpen()
val result = callbacks.loadRefreshedSession()
try {
    ensureOpen()
} catch (closeError: CancellationException) {
    withContext(NonCancellable) {
        try {
            callbacks.discardLoadedSession(result)
        } catch (discardError: Exception) {
            discardError.fatalErrorOrNull()?.let { throw it }
            if (discardError !== closeError) closeError.addSuppressed(discardError)
        }
    }
    throw closeError
}
return result
```

- [ ] Run both tests and adjacent coordinated-session close tests; confirm exactly-once discard and no commit.

### Task 2: iOS Terminal HTTP Cancellation Precedence

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

**Interfaces:**
- Consumes: public `NetworkClient.send`, existing no-auth/no-lease test client, `Task.checkCancellation()`.
- Produces: unchanged network error classification for active callers and cancellation for a cancelled direct caller.

- [ ] Add an internal `@TaskLocal` synchronous test hook immediately after `.terminal(let error)` classification and a public-send regression that blocks there, cancels the send task, releases the hook, and expects `CancellationError`; run it to prove RED returns the backend error.
- [ ] Immediately after the hook, call `try Task.checkCancellation()` before body-limit enforcement and `throw error`.
- [ ] Run the new test plus existing backend-classification, transport-cancellation, and lease-arbitration controls.

### Task 3: Android Logger Failure Isolation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkEventRecorder.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

**Interfaces:**
- Consumes: `NetworkLogger.log`, `fatalErrorOrNull()`.
- Produces: one private `record(NetworkObservationEvent)` containment boundary.

- [ ] Add `response logger exception does not replace successful POST result`; confirm RED exposes the logger exception after one committed transport request.
- [ ] Add `response logger exception on replayed 401 does not skip invalidation`; confirm RED skips the expected unauthorized/invalidation result.
- [ ] Route all event types through:

```kotlin
private fun record(event: NetworkObservationEvent) {
    try {
        logger.log(event)
    } catch (error: Exception) {
        error.fatalErrorOrNull()?.let { throw it }
    }
}
```

- [ ] Add or retain a focused control proving wrapped JVM `Error` escapes, then run the focused pipeline tests.

### Task 4: Android Bounded Upload Progress Idle Barrier

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

**Interfaces:**
- Consumes: `System.nanoTime`, timed `Object.wait`, executor counters.
- Produces: internal `awaitExecutorIdleForTesting(timeoutMillis: Long = 5_000)`.

- [ ] Add a regression that blocks counted progress work, calls the barrier with a short timeout, verifies diagnostic field names, releases the work in `finally`, and proves a later default barrier succeeds.
- [ ] Replace untimed waits and unlimited stability loops with one monotonic deadline. On expiry throw:

```kotlin
AssertionError(
    "Upload progress executor did not become idle: acceptedWork=$acceptedWork, " +
        "completedWork=$completedWork, outstandingWork=${acceptedWork - completedWork}, " +
        "activeCount=${executor.activeCount}, poolSize=${executor.poolSize}"
)
```

- [ ] Run the regression and existing upload progress saturation/drain tests.

### Task 5: Required Runtime Sentinel Registries

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**Interfaces:**
- Consumes: existing exact-name fail-closed gate formats.
- Produces: synchronized sentinel registries only; no new gate mechanism.

- [ ] Add these exact iOS app tests to unit, coverage, and Ruby validator lists: `testMissingProtectedTokenNewerLoginNoOpDoesNotPublishAuthoritativeFailure()`, `testMissingProtectedTokenPublicationWaitsForOverlappingClearAggregate()`, `testAppAuthSessionCoordinatorCancellationInMissingTokenAdmissionSnapshotWindowDoesNotRequireLogin()`, and `testAppAuthSessionCoordinatorCancellationAfterMissingProtectedTokenCleanupAdmissionRequiresLogin()`.
- [ ] Add `ManagedSessionCollectorPublicationTests/testCollectorDeliversFirstTerminalResultThatArrivesBeforeContinuationPublication` and `ManagedSessionCollectorPublicationTests/testCallerCancellationAfterPublicationPreventsTaskStart` to the iOS package list and Ruby mirror.
- [ ] Add these exact OkHttp display names to Android's required map and smoke mirror: `successful publication fatal dispatch is attempted once while suspended()`, `failed publication fatal dispatch is attempted once while suspended()`, `completeResume dispatcher failure retries publication instead of hanging caller()`, and `failed request completeResume dispatcher rejection retries publication instead of hanging caller()`.
- [ ] Add these exact already-required Android app display names to the smoke mirror: `current token auth context cancellation after missing token cleanup admission completes login required()`, `missing token failure waits for aggregate cleanup finalization()`, `missing token cleanup failure waits for overlapping aggregate finalization()`, and `missing token generation no op does not publish authoritative failure()`.
- [ ] Run `bash -n`, `ruby -c`, the Ruby validator, and both Android smoke/required tasks.

### Task 6: Android Terminal Invalidation Close-Wins Contract

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

**Interfaces:**
- Consumes: existing controllable `UserSessionStore.withCurrentTokenSnapshot`, failure gate, coordinator close, and epoch admission APIs.
- Produces: documented/tested close-wins direct-owner teardown policy; no production source change.

- [ ] Add a deterministic test that pauses after snapshot action but before durable clear registration, closes the coordinator, then releases the snapshot boundary.
- [ ] Assert token preservation, `loginRequired == false`, consumed one-shot report/binding, and rejection of new epoch lease.
- [ ] Document that shared production access has no shutdown API and direct-owner teardown is close-wins in this pre-registration window.
- [ ] Run focused app coordinator tests and the required app-networking gate.

### Task 7: Integrated Verification And Review

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/progress.md`

- [ ] Run focused tests after every task and record RED/GREEN evidence in the corresponding issue.
- [ ] Run iOS package tests, iOS app wiring phase, Android network/app module tests, required-test tasks, validators, and `git diff --check` in all four repositories.
- [ ] Dispatch independent reviewers for iOS runtime, Android auth/logger, progress/gates, and cross-platform contract consistency.
- [ ] Address only findings within this design's scope, rerun affected verification, and mark the six issues complete with evidence.
