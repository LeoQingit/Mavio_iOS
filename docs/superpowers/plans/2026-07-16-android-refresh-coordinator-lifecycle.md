# Android Refresh Coordinator Lifecycle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Localize refresh-scope lifecycle to each Android coordinator and make reentrant close, failure aggregation, and retry admission linearizable.

**Architecture:** Keep scope as immutable identity and move lifecycle/completion state into coordinator-local records. Treat a live reentrant self-wait escape as provisional, validate exact-flight context, aggregate skipped callback failures, and recheck close state before each retry.

**Tech Stack:** Kotlin/JVM 17, kotlinx-coroutines 1.9.0, JUnit 5, Gradle required-test registries.

## Global Constraints

- The approved design at `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md` is authoritative.
- Android coordinator tasks execute sequentially because they share `TokenRefreshCoordinator.kt`.
- No public API widening and no request/transport quiescence accounting.
- Every production edit follows a compiling behavioral RED, GREEN, an explicit
  REFACTOR-or-no-refactor decision, focused/neighbor reruns, and its exact
  registry update.
- After every Task 1-5 nested commit, obtain independent review, commit only the
  parent `mavio-network` gitlink, obtain independent parent review, and only then
  start the next task.

**Integrated registry counts:** This plan executes in the batch orchestration
order. Task 1 sets the Android network exact count to `89`. After transport P1
and guardrail committed-outcome sentinels land, Tasks 2 through 5 set the count
to `95`, `96`, `98`, and `100` respectively. These integrated values supersede
the isolated-baseline count examples later in this plan.


Date: 2026-07-16

Status: Read-only planning complete

## Baseline and boundaries

- Authoritative design: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md` (`Status: Approved`).
- Android root: `/Users/leoqin/Developer/Mavio/mavio_android` at `3df06eb34284edc5d7b960b012d6958cac7b67ba`.
- Android network module: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` at `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8`.
- Both Android worktrees are clean at the mapped baseline.
- Scope: P1 coordinator-local scope lifecycle plus `N2-3`, `N2-4`, `N2-5`, and `P2-C` only.
- No public API widening, no request/transport-quiescence accounting, and no iOS production change belong in this slice.
- Android coordinator tasks must execute sequentially because they share `TokenRefreshCoordinator.kt`.

## Current implementation map

All line references below describe the fixed baseline.

| Concern | Exact location | Current behavior / defect |
|---|---|---|
| Scope identity and leaked mutable state | `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt:35-54` | `TokenRefreshScope` owns `retired`, `closeCompletion`, and `retiredFlightID`; this makes terminal state global to the reusable scope value. |
| Coordinator lifecycle state | `TokenRefreshCoordinator.kt:77-91` | `inFlights`, `retiredFlights`, `lifecycleFlights`, `scopeCloseStates`, unobserved failures, and reentrant-close fields are coordinator-local. |
| Scoped close/drain | `TokenRefreshCoordinator.kt:204-240` | `closeScopeAndDrain` reads scope-global completion/flight identity and permits exact live-flight reentry. |
| Scope close initiation | `TokenRefreshCoordinator.kt:271-329` | Only one coordinator can win `TokenRefreshScope.beginRetirement`; `scopeCloseStates` is removed after drain, while the shared scope keeps terminal state. |
| Flight admission/open checks | `TokenRefreshCoordinator.kt:331-388` | Admission checks coordinator close plus scope-global retirement. |
| Flight construction/context | `TokenRefreshCoordinator.kt:390-539` | `CurrentFlightContext` is installed for the task, commit, and discard; the close predicate captures coordinator close plus scope-global retirement. |
| Global close/reentrant handoff | `TokenRefreshCoordinator.kt:541-605` | A current flight is skipped to avoid self-wait; `waitingForReentrantFlightID` defers shared completion. |
| Loader retry loop | `TokenRefreshCoordinator.kt:612-640` | Retry admission checks coroutine activity but not coordinator close, scope close, or flight cancellation intent. |
| Scoped/global failure aggregation | `TokenRefreshCoordinator.kt:666-735` | Global finalization combines pending, fatal, and recorded drain failures; scoped failures are consumed by `(scope, flightID)`. |
| Flight task/result state | `TokenRefreshCoordinator.kt:756-815` | `taskFailure` records commit/load failure and lifecycle completion runs separately. |
| Live self-wait escape | `TokenRefreshCoordinator.kt:975-995` | `cancelAndDrain` detects the exact current flight, marks cancellation intent, and returns without cancelling or joining itself. |
| Missing skipped task failure | `TokenRefreshCoordinator.kt:1031-1080` | `takeRecordedDrainFailureForClose` reads only `drainFailure`; ordinary `taskFailure` is classified only by the normal drain path. |
| Escapable context capability | `TokenRefreshCoordinator.kt:1084-1089` | Context stores only flight and coordinator identity; inherited copies have no scope or coordinator-owned liveness validation. |
| Session ownership bridge | `mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt:112-166,251-277` | Owned sessions drain the coordinator; borrowed sessions drain one scope. Both expose only a `Unit` return, so provisional reentrant completion is not distinguishable. |
| Client drain publication | `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt:46-49,452-545` | The elected client drain owner completes `drainCompletion` from the immediate auth `closeAndDrain` return, even when the coordinator's final completion is pending. |
| Required runtime inventory | `mavio-network/build.gradle.kts:71-172,242-289` | `requiredNetworkTests` names exact display identities and verifies actual execution. New sentinels must be added here. |
| Required inventory mirror | `mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt:28-54,441-565` | The baseline count is `86`; this plan contributes nine sentinels, while the integrated task positions use `89`, `95`, `96`, `98`, and `100`. |

## Exact production file set

### Modify

1. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
   - Make scope lifecycle state coordinator-local.
   - Validate scope and live-flight registration for reentrant context.
   - Preserve skipped current-flight ordinary failures.
   - Return an internal pending/final drain result for the session bridge.
   - Recheck coordinator/scope/flight state at every loader-attempt boundary.

2. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
   - Define the module-internal auth drain result type.
   - Add an internal `CoordinatedAuthSession` drain method that preserves owned-versus-borrowed routing and returns pending final completion only for valid live reentry.
   - Keep public `closeAndDrain(): Unit` behavior and signatures unchanged.

3. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
   - Recognize the built-in coordinated session's internal drain result.
   - Complete client `drainCompletion` immediately only for final completion.
   - For a pending result, attach one completion handler to the coordinator-owned `Deferred<Unit>`; do not create request accounting or a second transport drain.

4. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
   - Add seven coordinator regressions and use the existing deterministic loader/barrier helpers.

5. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
   - Add two `NetworkClient`/owned-`CoordinatedAuthSession` integration regressions.

6. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
   - Add all nine exact test identities to `requiredNetworkTests` in the same task as their tests.

7. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
   - Mirror the nine identities in `ExpectedRequiredTestGroups` and use the
     controller ledger at every task boundary, ending this plan at `100`.

### Do not modify

- `mavio-network/src/main/kotlin/com/mavio/network/core/DrainableCloseable.kt`: retain the public `suspend fun closeAndDrain()` surface.
- `mavio-app-networking/**`: no app state or app coordinator behavior is required for these five network-module roots.
- iOS source/tests: the Android slice is independently implementable.
- GitHub/remote CI and Android GitHub configuration: binding exclusion.

## Exact state and internal types

### 1. Immutable public scope identity

Keep `TokenRefreshScope` with only its private `UUID`, constructor, equality, and hash code. Remove `retired`, `closeCompletion`, `retiredFlightID`, `beginRetirement`, and `isRetired` from the scope object.

### 2. Coordinator-local scope lifecycle

Add private `TokenRefreshScopeLifecycleState`, owned by one `TokenRefreshCoordinator`, with these exact responsibilities:

```kotlin
private class TokenRefreshScopeLifecycleState {
    val retired = AtomicBoolean(false)
    val retiredFlight = CompletableDeferred<TokenRefreshFlight?>()
    val initiationCompletion = CompletableDeferred<Unit>()
    val closeCompletion = CompletableDeferred<Unit>()
    @Volatile var retiredFlightID: Long? = null
}
```

Store it in:

```kotlin
private val scopeLifecycleStates =
    ConcurrentHashMap<TokenRefreshScope, TokenRefreshScopeLifecycleState>()
```

Use `scopeLifecycleStates.computeIfAbsent(refreshScope) { TokenRefreshScopeLifecycleState() }` whenever a coordinator first admits or closes a scope. Keep terminal entries persistent: repeated close calls must join the same final completion/failure. Do not remove a state after drain. The spec explicitly requires persistence, and unrealistic client-side scope volume is excluded.

State transitions:

1. `Open`: `retired == false`; flight join/replacement/new admission is legal while the coordinator is open.
2. `Retiring`: the coordinator-local CAS sets `retired == true` before reading/removing its local flight.
3. `Closed`: `closeCompletion` settles exactly once after the matching coordinator's admitted commit/discard and lifecycle aggregation finish.

`inFlights`, `retiredFlights`, and scoped failure records remain coordinator-local and keyed by the same immutable scope value.

### 3. Reentrant context capability

Extend private `CurrentFlightContext` to carry:

```kotlin
private class CurrentFlightContext(
    val flight: TokenRefreshFlight,
    val coordinatorIdentity: Any,
    val refreshScope: TokenRefreshScope
)
```

Add `TokenRefreshCoordinator.isLiveCurrentFlightContext(context)` and add `val refreshScope: TokenRefreshScope` to `TokenRefreshFlight`. The helper validates all four bindings under `mutex`:

- coordinator object identity matches;
- context scope equals the flight's registered scope;
- context flight identity is the exact registered flight;
- that exact flight is still present in `lifecycleFlights`.

Do not use `didRequestTaskCancellation` as liveness; close sets it while a commit/discard callback is still a valid self-wait dependency. Removing the flight from `lifecycleFlights` invalidates inherited stale contexts without mutating escaped context copies.

### 4. Skipped-flight final failure

Add one-shot `TokenRefreshFlight.takeSkippedTaskFailureForClose()` that classifies the skipped flight's terminal task/result failure with the same `drainFailureForClose` rules as normal `cancelAndDrain`:

- native/wrapped cancellation is not a close failure;
- ordinary `TokenRefreshCommitError` unwraps to its exact underlying exception;
- fatal remains dominant;
- an already-recorded discard/cleanup failure is not inserted twice.

Call it only while resolving the matching `waitingForReentrantFlightID`. Merge it with lifecycle failure into `pendingReentrantCloseFailure` before `finishCloseFromCompletedFlights()` settles `closeCompletion`.

### 5. Internal pending/final auth drain result

Define in `AuthSession.kt`, with module-internal visibility only:

```kotlin
internal sealed interface AuthDrainResult {
    data object Complete : AuthDrainResult
    data class Pending(val completion: Deferred<Unit>) : AuthDrainResult
}
```

Add internal `TokenRefreshCoordinator.closeAndDrainResult()`, `TokenRefreshCoordinator.closeScopeAndDrainResult(refreshScope)`, and `CoordinatedAuthSession.closeAndDrainResult()`. Contract:

- ordinary first/losing callers await final completion and return `Complete` or throw the final failure;
- a validated live self-dependent callback returns `Pending(sharedCompletion)`;
- stale, foreign, scope-mismatched, or no-longer-registered contexts await the shared completion;
- public `closeAndDrain(): Unit` delegates and intentionally ignores only the live callback's `Pending`, preserving the accepted deadlock escape.

`NetworkClient` special-cases its built-in `CoordinatedAuthSession` internally; other `DrainableCloseable` auth implementations retain the existing final-`Unit` contract. On `Pending`, install one `invokeOnCompletion` handler that settles client `drainCompletion` from the coordinator's final success/failure. The reentrant client call may return, but later external/repeated client drains must await and observe that shared result.

### 6. Retry admission state

Add `TokenRefreshFlight.ensureOpenForAttempt()` guarded by the flight mutex. It throws native `CancellationException` when either:

- the coordinator-local `isCoordinatorClosed` predicate is true; or
- `didRequestTaskCancellation` is true.

Call it before each loader attempt and after catching an ordinary exception, in this precedence order:

1. fatal identity;
2. native/wrapped cancellation identity;
3. coordinator/scope/flight closure as native cancellation;
4. deterministic terminal `InvalidRequest`/`Unauthorized` classification;
5. retry only while still open.

## Deterministic hooks and barriers

| Hook/barrier | Location | Use |
|---|---|---|
| Existing `afterFlightLifecycleRemoval` | `TokenRefreshCoordinator.testing` / `startFlight.onLifecycleTerminated` | Prove flight F is absent from coordinator lifecycle state before releasing its escaped stale child. |
| Existing `BlockingRefreshLoader.commitHook` | `TokenRefreshCoordinatorTest.kt:3810-3860` | Enter live commit, call reentrant close, signal return, and block/release deterministically. |
| Existing `BlockingRefreshLoader(commitError = ...)` | Same helper | Produce exact ordinary commit failure after the reentrant close handoff. |
| Existing `TargetDrainTestException` | `TokenRefreshCoordinatorTest.kt:3974-3975` | Preserve exception identity through coroutine stack-trace recovery. |
| `CompletableDeferred<Unit>` start/release barriers | Both test files | Establish commit/load/close boundary before every negative completion assertion. |
| `CoroutineStart.UNDISPATCHED` | New scoped/client drain tests | Ensure a drain coroutine has entered production code before checking `isCompleted`. |
| Detached `SupervisorJob` plus inherited context | Pattern at `TokenRefreshCoordinatorTest.kt:471-581` | Reproduce legal escaped stale context for `P2-C`. |

No wall-clock response delay, short timeout as a lock proxy, sleep, or scheduler luck is permitted. Timeouts may guard eventual cleanup only after an explicit reached-boundary signal.

## Exact new test inventory

### `TokenRefreshCoordinatorTest` (seven)

1. `closing shared scope on one coordinator leaves same scope open on another()`
   - One `TokenRefreshScope`, coordinators A/B, borrowed sessions A/B.
   - Start B load, close A, finish B, then refresh B again.
   - Assert B loads/commits twice, discards zero, and A's close does not retire B's pair.

2. `same scope close and drain waits only for matching coordinator flight()`
   - Block B after commit begins; A has no flight.
   - Complete A scoped drain, start B scoped drain undispatched, and assert B remains pending only after the commit-start signal.
   - Release B and assert both B refresh and B drain finish.

3. `same scope coordinator local drain preserves matching commit failure()`
   - Repeat the prior topology with exact `TargetDrainTestException` from B commit.
   - Assert A drain succeeds; B refresh, B drain, and repeated B drain observe the exact failure; B commits once and never discards.

4. `stale inherited callback context awaits newer global drain failure()`
   - Flight F launches detached child D during commit.
   - Await F result and `afterFlightLifecycleRemoval`.
   - Flight G blocks in commit and will throw exact `TargetDrainTestException`.
   - Start ordinary global drain, then release D into an
     `async(start = CoroutineStart.UNDISPATCHED)` close call. The constructor
     return is the contested-boundary proof: old production returns completed,
     while fixed production suspends on shared close completion.
   - Release G; assert ordinary owner, D, and repeated drain observe the same failure identity.

5. `reentrant close and drain preserves skipped current ordinary commit failure()`
   - Live F commit calls coordinator `closeAndDrain`, signals provisional return, then throws exact ordinary failure.
   - Assert an external drain remains pending before commit release.
   - Assert refresh, external drain, and repeated drain all observe the exact failure; one commit, zero discards.

6. `reentrant global close during retryable refresh load does not retry()`
   - Attempt one calls coordinator `closeAndDrain` and then throws retryable ordinary E.
   - Assert native cancellation, one load, zero commits/discards, and later ordinary drain completion.

7. `reentrant scoped close during retryable refresh load does not retry()`
   - Same as the prior test, but attempt one calls `closeScopeAndDrain(exactScope)`.
   - Assert native cancellation and exactly one loader invocation for the coordinator-local pair.

### `NetworkPipelineTest` (two)

8. `network client reentrant auth drain waits for final coordinator completion()`
   - Construct public `CoordinatedAuthSession`, public `NetworkSessionOwner`, and `NetworkClient(closeAuthSessionOnClose = true)`.
   - Direct refresh enters commit; commit calls the initial `client.closeAndDrain`, signals its provisional return, and blocks.
   - Start external client drain undispatched and assert pending after the callback signal.
   - Release commit; assert refresh and external/repeated client drain succeed.
   - Close `NetworkSessionOwner` in cleanup.

9. `network client reentrant auth drain publishes skipped commit failure()`
   - Same public topology, but commit throws an identity-preserving ordinary exception after the reentrant client drain returns.
   - Assert refresh and every external/repeated client drain observe the same failure identity.
   - This is the end-to-end composition guard for `N2-3` plus `N2-4`.

Add all nine strings verbatim to both `requiredNetworkTests` and
`ExpectedRequiredTestGroups` over Tasks 1 through 5. Use the integrated count
at each task boundary rather than adding all nine before their tests exist.

## Sequential TDD tasks

Run all commands from `/Users/leoqin/Developer/Mavio/mavio_android` with:

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
```

### Required Repository Boundary After Every Task 1-5

Use the exact task file set shown below. No nested SHA may remain ahead of its
parent gitlink while another same-write-set task starts.

| Task | Nested explicit paths | Nested commit | Parent commit | Review artifacts |
| --- | --- | --- | --- | --- |
| 1 | `src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`, `src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt` | `fix: localize Android refresh scope lifecycle` | `chore: advance Android scope lifecycle` | `android-coordinator-task-1-nested.md`, `android-coordinator-task-1-parent.md` |
| 2 | `src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`, `src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt` | `fix: validate live Android refresh close context` | `chore: advance Android refresh context validation` | `android-coordinator-task-2-nested.md`, `android-coordinator-task-2-parent.md` |
| 3 | `src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`, `src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt` | `fix: retain reentrant Android refresh drain failure` | `chore: advance Android refresh failure retention` | `android-coordinator-task-3-nested.md`, `android-coordinator-task-3-parent.md` |
| 4 | `src/main/kotlin/com/mavio/network/auth/AuthSession.kt`, `src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`, `src/main/kotlin/com/mavio/network/core/NetworkClient.kt`, `src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`, `build.gradle.kts`, `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt` | `fix: defer Android client auth drain publication` | `chore: advance Android auth drain publication` | `android-coordinator-task-4-nested.md`, `android-coordinator-task-4-parent.md` |
| 5 | `src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`, `src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt` | `fix: stop Android refresh retries after close` | `chore: advance Android close-aware refresh retries` | `android-coordinator-task-5-nested.md`, `android-coordinator-task-5-parent.md` |

For each row execute this exact order:

1. Stage only the row's nested paths in
   `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`, run
   `git diff --cached --check`, and create the named nested commit.
2. Dispatch an independent reviewer against that nested SHA and the exact task
   section. The reviewer writes the row's exact nested review artifact under
   `/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/reviews/`
   and must report `CLEAN` before integration.
3. From `/Users/leoqin/Developer/Mavio/mavio_android`, run
   `git add mavio-network`, verify `git diff --cached --name-only` prints only
   `mavio-network`, and create the named parent commit.
4. Dispatch a different independent reviewer against the parent SHA. The row's
   exact parent review artifact under `.superpowers/sdd/reviews/`
   must prove the gitlink equals
   the reviewed nested SHA and no other parent path changed.
5. Start the next coordinator task only after both reviews are clean.

### Task 1: Coordinator-local scope lifecycle (P1)

Files: `TokenRefreshCoordinator.kt`, `TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `NetworkGradleSmokeTest.kt`.

1. Add tests 1-3 only, using `scopedSession`, one shared scope, two coordinators, `BlockingRefreshLoader`, and explicit commit barriers.
2. Run RED:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.closing shared scope on one coordinator leaves same scope open on another' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.same scope close and drain waits only for matching coordinator flight' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.same scope coordinator local drain preserves matching commit failure' \
  --rerun-tasks
```

Expected RED: B is cancelled/retired by A, B drain returns before its callback, and/or B's exact failure is not owned by B's drain.

3. Make `TokenRefreshScope` immutable-only; add persistent `scopeLifecycleStates`; route `ensureOpen`, `startFlight`, scope close/drain, global close handoff, and scoped failure consumption through the matching coordinator-local state.
4. Run the three focused tests GREEN.
5. Run neighboring scoped controls:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.commit callback may join active flight on different coordinator' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.scoped session close keeps sibling scope open' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.scoped session close keeps sibling scope open with close and drain' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.borrowed close and drain waits only for target scope during global close' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.scoped close and drain consumes discard failure before global drain' \
  --rerun-tasks
```

6. Record `no refactor needed` or perform only a bounded private lifecycle-state
   cleanup; rerun the focused and neighboring commands.
7. Add the three required identities to both exact registries; set count to
   `89`; run:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
```

8. Execute the Task 1 repository boundary protocol above.

### Task 2: Reject stale escaped current-flight context (P2-C)

Files: `TokenRefreshCoordinator.kt`, `TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `NetworkGradleSmokeTest.kt`.

1. Add test 4 without changing production. Use the existing lifecycle-removal
   acknowledgment and newer blocked flight. Release the escaped child into an
   `UNDISPATCHED` close call so old production completes synchronously instead
   of suspending on the newer global drain.
2. Run the compiling behavioral RED:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.stale inherited callback context awaits newer global drain failure' \
  --rerun-tasks
```

Expected RED: D completes before G finishes and misses G's final failure. A
compile/discovery failure is invalid evidence.

3. Add scope identity to `CurrentFlightContext`; validate coordinator, scope, flight, and `lifecycleFlights` membership under the coordinator mutex before bypassing an already-started global close.
4. Run test 4 GREEN.
5. Run live/stale/foreign controls:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.stale inherited callback context after flight completion remains legal' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.stale inherited callback context may join newer active flight' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain during commit does not complete global close before commit finishes' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain during externally draining commit does not self wait' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.foreign coordinator close and drain waits for target commit' \
  --rerun-tasks
```

6. Record `no refactor needed` or perform only a bounded private context
   validation cleanup; rerun the focused and neighboring commands.
7. Mirror the identity; set count to `95`; run:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
```
8. Execute the Task 2 repository boundary protocol above.

### Task 3: Preserve skipped current-flight ordinary failure (N2-4)

Files: `TokenRefreshCoordinator.kt`, `TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `NetworkGradleSmokeTest.kt`.

1. Add test 5 with exact exception identity, provisional reentrant return, external pending assertion, and repeated drain assertion.
2. Run RED:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain preserves skipped current ordinary commit failure' \
  --rerun-tasks
```

Expected RED: refresh sees E, while external/repeated drains incorrectly succeed.

3. Add one-shot skipped-flight terminal classification and merge it before reentrant global completion; preserve fatal dominance and suppression ordering.
4. Run test 5 GREEN.
5. Run neighboring failure controls:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.foreign coordinator and external close and drain observe same target failure' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.external close and drain observes non fatal discard failure after reentrant close and drain' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain waits for skipped current flight before reporting other drain failure' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant global close publishes flight cleanup failure' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant global close publishes lifecycle termination failure' \
  --rerun-tasks
```

6. Record `no refactor needed` or perform only a bounded private failure
   classification cleanup; rerun the focused and neighboring commands.
7. Mirror the identity; set count to `96`; run:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
```
8. Execute the Task 3 repository boundary protocol above.

### Task 4: Publish client drain only from final auth completion (N2-3)

Files: `AuthSession.kt`, `TokenRefreshCoordinator.kt`, `NetworkClient.kt`, `NetworkPipelineTest.kt`, `build.gradle.kts`, `NetworkGradleSmokeTest.kt`.

1. Add tests 8-9 with the public owner/session/client topology and explicit callback/external-drain barriers.
2. Run RED:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkPipelineTest.network client reentrant auth drain waits for final coordinator completion' \
  --tests 'com.mavio.network.NetworkPipelineTest.network client reentrant auth drain publishes skipped commit failure' \
  --rerun-tasks
```

Expected RED: external client drain completes while commit is blocked and misses the later commit failure.

3. Add internal `AuthDrainResult`; make coordinator and coordinated session return `Pending(sharedCompletion)` only for validated live reentry.
4. In the elected `NetworkClient` drain owner, publish `drainCompletion` from `Complete` or the pending completion handler, not from provisional return. Keep `activeDrainClient` recursion prevention and existing close-failure combination.
5. Run tests 8-9 GREEN.
6. Run neighboring client/coordinator controls:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkPipelineTest.network client close and drain awaits drainable auth session' \
  --tests 'com.mavio.network.NetworkPipelineTest.network client close and drain continues auth drain after first caller cancellation' \
  --tests 'com.mavio.network.NetworkPipelineTest.network client close and drain ignores reentrant drain from auth session' \
  --tests 'com.mavio.network.NetworkPipelineTest.network client close and drain aggregates owned transport and auth drain failures' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain during commit does not complete global close before commit finishes' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain preserves skipped current ordinary commit failure' \
  --rerun-tasks
```

7. Record `no refactor needed` or perform only a bounded internal drain-result
   cleanup; rerun the focused and neighboring commands.
8. Mirror both identities; set count to `98`; run:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
```
9. Execute the Task 4 repository boundary protocol above.

### Task 5: Close-aware loader retry admission (N2-5)

Files: `TokenRefreshCoordinator.kt`, `TokenRefreshCoordinatorTest.kt`, `build.gradle.kts`, `NetworkGradleSmokeTest.kt`.

1. Add tests 6-7, each with `maxRefreshAttempts = 3`, an attempt counter, reentrant global/scoped close, and a retryable ordinary exception.
2. Run RED:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant global close during retryable refresh load does not retry' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant scoped close during retryable refresh load does not retry' \
  --rerun-tasks
```

Expected RED: callback count reaches three and the final ordinary exception escapes instead of native cancellation after close.

3. Add flight-mutex attempt admission and invoke it before every attempt and after ordinary catch classification, using the coordinator-local scope predicate from Task 1.
4. Run tests 6-7 GREEN.
5. Run precedence controls:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.coordinator does not retry terminal unauthorized during refresh load' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.coordinator does not retry deterministic invalid request during refresh load' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.cancellation wins over terminal unauthorized refresh load failure' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.wrapped cancellation load failure is not retried' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.fatal JVM error during refresh load escapes without retry or flight wrapping' \
  --rerun-tasks
```

6. Record `no refactor needed` or perform only a bounded private attempt-check
   cleanup; rerun the focused and neighboring commands.
7. Mirror both identities; set the controller boundary count to `100`; run:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
```
8. Execute the Task 5 repository boundary protocol above.

### Task 6: Integrated local gates and review

1. Verify exact registry/mirror and required execution:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks
./gradlew --no-daemon --dependency-verification strict :mavio-network:requiredNetworkTests --rerun-tasks
```

2. Run the two touched classes together:

```bash
./gradlew --no-daemon --dependency-verification strict :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest' \
  --tests 'com.mavio.network.NetworkPipelineTest' \
  --rerun-tasks
```

3. Run network and app-neighbor gates:

```bash
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:check :mavio-app-networking:test --rerun-tasks
```

4. Repeat the nine new tests at least three times with `--rerun-tasks`; no test may depend on sleep, delayed HTTP headers, or a timeout-only negative assertion.
5. Obtain independent spec-compliance and code-quality review. Review must explicitly check P1-A/N2-3/N2-4/N2-5/P2-C deduplication, exact final failure identity, fatal suppression order, and unchanged public API.

## Acceptance matrix

| Requirement | Sentinel(s) |
|---|---|
| Scope terminal state belongs to exact `(coordinator, scope)` | Tests 1-3 |
| Repeated scoped closes join same final success/failure | Test 3 |
| Live callback self-wait escape remains nonblocking | Existing reentrant commit/discard controls plus tests 5, 8, 9 |
| Stale escaped context cannot false-complete later drain | Test 4 |
| Skipped ordinary commit failure reaches final coordinator drain | Test 5 |
| Client global drain settles only from coordinator final completion | Tests 8-9 |
| Loader does not retry after global or scoped close | Tests 6-7 |
| Fatal/cancellation/ordinary precedence unchanged | Task 3 and Task 5 neighboring controls |
| Exact required inventory cannot drift | `requiredNetworkTests`, smoke mirror, controller boundary `100`, required task |
| Public API unchanged | No change to `DrainableCloseable`, public constructors, or public close signatures |

## Planning risks to reject during implementation

- Do not forbid one scope value across coordinators; that is supported behavior and would hide P1 rather than fix it.
- Do not remove coordinator-local terminal scope state after close; repeated close must join the same outcome.
- Do not validate stale context with coordinator identity alone or `didRequestTaskCancellation`.
- Do not make a live callback await its own flight.
- Do not complete client drain from the provisional session return.
- Do not create a second independent close/drain coroutine owner when a completion callback on the existing coordinator-owned `Deferred` is sufficient.
- Do not duplicate task failure in both `pendingReentrantCloseFailure` and `unobservedDrainFailures`.
- Do not move commit/discard callbacks out of their current `NonCancellable` durable boundary.
- Do not change retry count, terminal error classification, or failure-report gates beyond the close admission check.
