# Login Auth Admission Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make cancelled login begin revoke publication authority and make login commit cancellation-aware at one durable store-write admission boundary.

**Architecture:** Preserve durable session retirement while separating generation publication from token-store admission. Implement platform-native cancellation checks and exact pending-authorization revocation, then make admitted store mutation non-cancellable and exactly once.

**Tech Stack:** Swift 6 concurrency/XCTest, Kotlin/JVM 17/kotlinx-coroutines/JUnit 5, existing app auth coordinators and UserCore stores.

## Global Constraints

- The approved design at `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md` is authoritative.
- No public API widening, auth-state-machine expansion, or rollback of completed session retirement.
- `G2-A` is the sole owner of the seven pre-existing iOS validator omissions and must land first. This plan only adds its four login identities.
- Parallelism is limited to RED/GREEN work in disjoint physical iOS and Android worktrees. Serialize validators, root commits, reviews, and integrated gates; same-platform tasks sharing coordinator files remain sequential.
- Every production edit follows behavioral RED, GREEN, and an explicit REFACTOR-or-no-refactor decision, then updates its exact required-test registry.
- After each task, commit only its explicit paths and obtain an independent spec-compliance/code-quality review of that SHA before the next same-platform task.


Date: 2026-07-16

Status: planning only; no tracked source, test, build, or documentation file was edited.

## Goal

Implement the approved login semantics from
`docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md` on iOS
and Android:

- A cancelled login begin keeps retirement and the replacement epoch durable,
  but does not publish or retain a usable pending commit generation.
- Cancellation visible before the exact login store-write admission point wins,
  writes no token, and revokes the exact pending login authorization.
- Once the store-write admission point is passed, token mutation, session
  generation mutation, pending-state consumption, and authorization
  finalization complete non-cancellably and exactly once.
- iOS preserves the nonthrowing facade (`0` from begin, `false` from commit).
- Android preserves native `CancellationException` before commit admission and
  proves same-coroutine code does not run after a cancelled begin.
- Close and newer-login supersession retain their current authority.

This map is scoped to login begin/commit admission only. It does not include the
other P1 production items, P1 guardrail implementation, or P2 remediation from
the batch design.

## Audited Baselines And Worktrees

- iOS root: `/Users/leoqin/Developer/Mavio/mavio_ios` at `c2ee80c`; the approved
  spec's fixed implementation baseline is `c07695a75db5925a85db5ca12f75bfab4e1c0113`.
- iOS package gitlink: `Packages/MavioNetwork` at
  `f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71` (unchanged by this slice).
- Android root: `/Users/leoqin/Developer/Mavio/mavio_android` at
  `3df06eb34284edc5d7b960b012d6958cac7b67ba`.
- Android package gitlink: `mavio-network` at
  `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8` (unchanged by this slice).
- The 18 pre-existing modified iOS issue/plan documents are user-owned and must
  remain untouched. Android's unrelated worktree is clean at the audited root.
- The requested report path is ignored by `.superpowers/sdd/.gitignore`; it is
  not a tracked deliverable.

## Approved State Machines

### Begin login

1. Acquire the existing serialized session-transition owner.
2. Reject cancellation before transition ownership using current behavior.
3. Retire the old store session, retire the old epoch, rotate the refresh scope,
   open the replacement epoch, and publish the pending `(generation, epoch,
   authorization)` as one durable transition.
4. Before returning the generation, inspect the initiating caller's
   cancellation state.
5. If cancelled, clear/revoke only the pending record created by this begin,
   preserve the cleared store and open replacement epoch, then:
   - iOS internal coordinator throws `CancellationError`; the existing facade
     maps it to reserved generation `0`.
   - Android throws the caller's native `CancellationException`; code after
     the call in the same coroutine must not execute.
6. If active, return the generation unchanged.

### Commit login

1. Serialize through the existing coordinator transition owner.
2. Validate the exact nonzero generation, pending generation, pending epoch,
   current epoch, and open epoch.
3. Reach one cancellation-aware store-write admission checkpoint.
4. If caller cancellation is visible at that checkpoint, do not mutate the
   store, revoke/consume only that exact pending record, and return/throw the
   platform-native pre-admission result.
5. If admitted, finish store generation/token/login-required mutation and all
   coordinator bookkeeping without observing later caller cancellation.
6. A second commit with the same generation must fail, whether the first was
   cancelled before admission or completed after admission.

The checkpoint belongs at the existing store authorization seam, not merely at
method entry. A method-entry check would miss cancellation while waiting at the
test hook or store mutex, while a post-write check would allow result/state
disagreement.

## Exact iOS Map

### Production files

1. `Mavio/Networking/AppAuthSessionCoordinator.swift`
   - `actor AppAuthSessionCoordinator` starts at line 392.
   - Pending login state is currently:

     ```swift
     private var pendingAuthSessionCommit: (
         generation: UInt64,
         epoch: NetworkSessionEpoch,
         authorization: AppAuthSessionCommitAuthorization
     )?
     ```

   - Current internal begin signature at line 707:

     ```swift
     func beginAuthSessionCommit() async throws -> UInt64
     ```

   - Current internal commit signature at line 838:

     ```swift
     func commitAuthSession(
         _ jwt: JwtDetail,
         expectedSessionGeneration: UInt64
     ) async -> Bool
     ```

   - `retireCurrentSessionAndOpenNextEpoch(recordPendingAuthSessionCommit:)`
     at lines 730-772 performs the durable retirement, scope rotation, epoch
     open, and pending authorization publication.
   - `clearPendingAuthSessionCommit()` at lines 866-869 revokes and clears
     unconditionally. Add an exact-match variant rather than using this broad
     helper from a cancellation path.
   - `AppAuthSessionCommitAuthorization` at lines 283-306 and
     `AppAuthSessionCoordinatorLifecycle` at lines 308-385 are the existing
     close/write authorization seam. Do not add a second lifecycle framework.

2. `Mavio/Domain/UserCore.swift`
   - `UserCore` is an actor; its login token mutation is synchronous once actor
     execution begins.
   - Current method signature at lines 185-199 remains source-compatible:

     ```swift
     func updateTokenIfSessionGeneration(
         token: Token,
         expectedGeneration: UInt64,
         authorization: AppAuthSessionCommitAuthorization
     ) -> Bool
     ```

   - Change only the authorization entry used by this login-specific overload.
     `retireSession(authorization:)` at lines 109-116 must retain its current
     cancellation-independent `enterWriteBoundary()` behavior.

3. `Mavio/Networking/NetworkClient.swift`
   - No production edit is expected.
   - Public begin remains:

     ```swift
     public static func beginAuthSessionCommit() async -> UInt64
     ```

     It already maps the coordinator throw through `try?` to `0` at lines
     188-192.
   - Public commit remains:

     ```swift
     public static func commitAuthSession(
         _ jwt: JwtDetail,
         expectedSessionGeneration: UInt64
     ) async -> Bool
     ```

### iOS internal interface changes

Keep all public and actor method signatures unchanged. Add these narrow
internal operations:

```swift
private func revokePendingAuthSessionCommit(
    matchingGeneration generation: UInt64,
    epoch: NetworkSessionEpoch,
    authorization: AppAuthSessionCommitAuthorization
)
```

This helper must compare generation and epoch plus authorization object identity
(`===`), revoke that authorization, and clear the slot only while the same
record is still current. Existing broad `clearPendingAuthSessionCommit()`
remains for close/newer-login supersession.

Extend the existing authorization, rather than changing the store interface:

```swift
func enterLoginCommitWriteBoundary() -> Bool
var wasRejectedForCallerCancellation: Bool { get }
```

`enterLoginCommitWriteBoundary()` defines the checkpoint: if `Task.isCancelled`
is already true, it records caller-cancellation rejection and revokes the
pending lifecycle entry; otherwise it calls the existing
`enterWriteBoundary()`. Cancellation after that check is post-admission. The
store mutation is synchronous after successful authorization entry. Protect the
rejection flag with a private `NSLock` on the existing authorization object so
the coordinator can still distinguish cancellation if actor reentrancy lets
close remove the lifecycle entry before the `UserCore` call returns.

After `UserCore` returns:

- A caller-cancellation rejection clears only the exact pending tuple and
  returns `false`.
- An admitted successful write runs the existing post-store hook, finishes the
  exact authorization, clears the exact pending tuple, and returns `true`
  without any new cancellation check.
- Close rejection and stale generation continue returning `false` under the
  existing close/write ordering.
- Newer-login supersession still uses broad clearing and therefore remains
  authoritative over an old suspended commit.

### Existing iOS hooks and helpers

`AppAuthSessionCoordinator` already accepts all hooks needed for deterministic
tests:

```swift
afterSessionRetirementForTesting: @escaping @Sendable () async -> Void = {}
beforeAuthSessionCommitUserCoreUpdateForTesting:
    @escaping @Sendable () async -> Void = {}
afterAuthSessionCommitUserCoreUpdateForTesting:
    @escaping @Sendable () async -> Void = {}
```

- `afterSessionRetirementForTesting` runs after the store retirement but before
  old-scope close, replacement epoch open, and pending publication. It is the
  correct arrival hook for cancelled begin publication.
- `beforeAuthSessionCommitUserCoreUpdateForTesting` runs after coordinator
  generation/epoch validation and immediately before the `UserCore` call. It
  is the correct pre-admission arrival hook.
- `afterAuthSessionCommitUserCoreUpdateForTesting` runs after the store write
  and before authorization finalization/pending consumption. It proves that
  post-admission cancellation cannot interrupt bookkeeping.

`MavioTests/NetworkWiringTests.swift` already contains:

- `private actor AsyncGate` at lines 6686-6781 with `open()`, `wait()`, and
  `wait(timeoutNanoseconds:)`.
- `XCTAssertGateOpens(...) async -> Bool` at lines 6450-6460 for positive
  arrival handshakes.
- `XCTAssertThrowsErrorAsync(...)` at lines 6435-6447.
- `CancellationActionBox` at lines 6495-6511.
- Existing close-before and close-after login commit controls at lines
  2468-2572.
- Existing newer-login supersession control at lines 2574-2619.

Because `AsyncGate.wait()` deliberately resumes on parent cancellation, a hook
that must remain blocked after cancelling the parent should wait from a
detached child (`await Task.detached { await release.wait() }.value`) or use a
small non-cancellation-propagating test helper. The arrival assertion must
always happen before cancellation; a short negative timeout is not an arrival
proof.

### iOS test and registry files

1. `MavioTests/NetworkWiringTests.swift`
2. `Scripts/run-network-unit-tests.sh`
   - App exact-result registry is in `assert_ios_app_xctest_executed`, currently
     lines 445-504.
3. `Scripts/run-network-coverage.sh`
   - Coverage exact-result registry is in
     `assert_ios_app_coverage_xctest_executed`, currently lines 669-728.
4. `Scripts/validate-network-ci-config.rb`
   - Canonical mirror is `IOS_APP_NETWORK_WIRING_REQUIRED_TESTS`, currently
     lines 85-139.
   - It feeds source validation and synthetic unit/coverage result probes at
     lines 1364-1425 and 1604-1630.

Add these exact XCTest identities to all three registries in the same change:

```text
testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement()
testPrecancelledAuthSessionCommitRejectsStoreAdmission()
testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit()
testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce()
```

The `G2-A` prerequisite repairs the unit/coverage/validator baseline from
`58/58/53` to `58/58/58`. It is the sole owner of these five pre-existing app
validator omissions:

```text
testTransitionLinearizesBeforeConcurrentLeaseFinish()
testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed()
testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed()
testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop()
testLeaseFinishLinearizesBeforeLaterTransition()
```

Do not add or repair those five names in this plan. In approved phase order,
Task 3 adds three commit-admission identities (`58 -> 61`) and Task 1 later adds
one begin-retirement identity (`61 -> 62`) in all three mirrors. Do not remove
currently required identities.

## Exact Android Map

### Production files

1. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
   - `AppAuthSessionStoreWriteFence` at lines 69-88 is the existing close/store
     write seam.
   - `PendingAuthSessionCommit` at lines 98-101 currently carries exact
     `generation: Long` and `epoch: Long`.
   - `AppAuthSessionCoordinator` begins at line 219.
   - `sessionTransitionMutex` is at line 241, `storeWriteFence` at line 243,
     `scopeEpoch` at line 260, and pending state at line 261.
   - Current begin signature at line 476:

     ```kotlin
     suspend fun beginAuthSessionCommit(): Long
     ```

   - Current commit signature at line 541:

     ```kotlin
     suspend fun commitAuthSession(
         jwt: JwtDetail,
         expectedSessionGeneration: Long
     ): Boolean
     ```

   - `retireCurrentSessionAndOpenNextEpoch(recordPendingAuthSessionCommit:)` at
     lines 500-539 owns durable retirement, scope rotation, epoch opening, and
     pending publication.
   - `close()` and `closeAndDrain()` close `storeWriteFence` at lines 1252-1283
     and 1286-1300. Preserve this authority.

2. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
   - Keep these interfaces unchanged:

     ```kotlin
     internal interface UserSessionWriteAuthorization {
         fun <T> withWriteBoundary(action: () -> T): T?
     }

     suspend fun updateTokenIfSessionGeneration(
         token: Token,
         expectedGeneration: Long,
         writeAuthorization: UserSessionWriteAuthorization
     ): Boolean
     ```

   - The exact generation check and authorization call are already co-located
     under the store mutex at lines 141-156. This is the correct admission seam.

3. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
   - No production edit is expected.
   - Public app signatures remain:

     ```kotlin
     suspend fun beginAuthSessionCommit(): Long
     suspend fun commitAuthSession(
         jwt: JwtDetail,
         expectedSessionGeneration: Long
     ): Boolean
     ```

### Android internal interface changes

Add an exact pending helper inside `AppAuthSessionCoordinator`:

```kotlin
private fun clearPendingAuthSessionCommitIfMatches(
    expected: PendingAuthSessionCommit
)
```

Equality on the existing data class gives exact generation/epoch matching. The
helper clears only when `pendingAuthSessionCommit == expected`.

Add one private adapter at the existing store seam:

```kotlin
private class LoginCommitStoreWriteAuthorization(
    private val callerContext: CoroutineContext,
    private val storeWriteFence: AppAuthSessionStoreWriteFence
) : UserSessionWriteAuthorization {
    override fun <T> withWriteBoundary(action: () -> T): T?
}
```

Its implementation delegates through `storeWriteFence.withWriteBoundary`,
calls `callerContext.ensureActive()` while the close fence lock is held, then
runs `action()`. That check is the single store-write admission checkpoint.
Cancellation after the check is post-admission; close before the fence lock or
before the check remains authoritative.

Wrap commit validation, hooks, store call, and bookkeeping in
`withContext(NonCancellable)` while retaining the original caller
`CoroutineContext` for the explicit admission check. Continue to hold
`sessionTransitionMutex` exactly as today. This removes accidental dependence
on the fast/contended behavior of `Mutex.withLock`:

- Exact stale/superseded generation still returns `false` after validation.
- Exact pending generation with a cancelled caller throws native
  `CancellationException`, clears only that pending record, and writes nothing.
- An admitted write runs to `didCommit`, post-store hook, pending clear, and
  return without parent-job cancellation interrupting it.

Add Android test hooks matching the established constructor pattern and iOS
names:

```kotlin
beforeAuthSessionCommitUserCoreUpdateForTesting: suspend () -> Unit = {}
afterAuthSessionCommitUserCoreUpdateForTesting: suspend () -> Unit = {}
```

Thread both through the companion `operator fun invoke(...)` and private
constructor. Invoke the first after exact pending/epoch validation but before
the store call. Invoke the second inside the admitted `NonCancellable` section
after the store call and before pending consumption.

For begin cancellation, preserve cancellable acquisition of
`sessionTransitionMutex`; do not make a queued, already-cancelled begin retire
the session. Keep the durable retirement body `NonCancellable`, capture the
exact `PendingAuthSessionCommit` it published, then check the original caller
before return. On cancellation, clear only that exact pending record and throw
the native cancellation. The retired store and opened epoch stay intact.

### Existing Android helpers and controls

`AppAuthSessionCoordinatorTest.kt` already imports and uses:

- `CompletableDeferred<Unit>` for deterministic arrival/release handshakes.
- `CoroutineStart.UNDISPATCHED` for same-coroutine fast-path discrimination.
- `currentCoroutineContext().job.cancel(...)` for self-cancellation.
- `runCurrent()` for test-scheduler progress.
- `withContext(NonCancellable)` for a release wait that must survive parent
  cancellation.
- `AtomicBoolean`, `AtomicInteger`, and `AtomicReference` for post-call and
  exactly-once sentinels.
- `BlockingRetireUserSessionStore` at lines 4332-4343. Its `retireSession()`
  release wait already executes inside begin's production `NonCancellable`
  retirement.
- `RecordingUserSessionStore` at lines 4366 onward for exact token,
  generation, and login-required assertions.
- `BlockingCommitUserSessionStore` at lines 4689-4720 for existing close/store
  tests. Prefer the new coordinator hooks for caller-cancellation tests so the
  checkpoint remains the real `UserCore` authorization seam.
- Existing close-before-store controls at lines 572-621.
- Existing stale/newer-login controls at lines 1031-1070.

The current Android begin test at lines 818-840 already proves durable
retirement and epoch opening. It must be strengthened with both:

- a variable assigned only after `beginAuthSessionCommit()` returns in the same
  coroutine, asserted to remain unset; and
- an attempted commit using the resulting store generation, asserted rejected.

Awaiting a cancelled `Deferred` is not enough because `await()` can throw even
after same-coroutine post-call code ran.

### Android test and registry files

1. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
2. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
   - `requiredAppNetworkingTests` starts at line 167.
   - `requiredAppNetworkingTests` task starts at line 275.
3. `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`
   - `ExpectedRequiredIdentityCount` is currently 76 at line 307.
   - The exact mirrored `AppAuthSessionCoordinatorTest` names start at line
     309.

Add these exact JUnit display identities to both Android mirrors:

```text
cancellation during login retirement still opens cleared next epoch()
pre-cancelled login commit rejects uncontended store admission()
login commit cancellation before store admission revokes pending generation()
login commit cancellation after store admission completes exactly once()
```

The first test already exists but is not required; strengthen it in place and
then register it. In approved phase order, Task 4 adds the three commit tests
(`76 -> 79`) and Task 2 later registers the strengthened begin test
(`79 -> 80`).

The current required task can still become `NO-SOURCE` before `doLast`; that is
the separate approved P1 guardrail slice. For this production slice, the
focused `:mavio-app-networking:test --tests ...` command is primary RED/GREEN
evidence, and `requiredAppNetworkingTests` is the inventory/mirror check.

## TDD Task Sequence

Each task is independently reviewable. To preserve approved delivery phases,
dispatch P1 commit-admission Tasks 3 and 4 first, then dispatch Auth/Close P2
begin-retirement Tasks 1 and 2, then Task 5. iOS tasks are serial because they
share coordinator/tests/registries; Android tasks are serial for the same
reason. The two platform RED/GREEN lanes may overlap only in disjoint physical
worktrees. Validators, commits, reviews, and Task 5 gates are serialized.

### Task 1: iOS cancelled begin revokes publication authority

**Files**

- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Mirror: `Scripts/run-network-unit-tests.sh`
- Mirror: `Scripts/run-network-coverage.sh`
- Mirror: `Scripts/validate-network-ci-config.rb`

**RED**

1. Add
   `testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement`.
2. Seed account A token/user and record generation.
3. Gate `afterSessionRetirementForTesting`, start direct coordinator begin,
   prove arrival, cancel, then release without cancellation propagation.
4. Assert direct `CancellationError`, old token/user cleared,
   `loginRequired == true`, and an epoch-1 lease can be acquired.
5. Read the retired store generation and attempt `commitAuthSession` with it;
   assert `false` and no token.
6. Begin a fresh login and prove it commits normally.
7. Current RED is that begin returns G and the abandoned G commits.

**GREEN**

1. Add the exact-match pending revocation helper.
2. After the durable retirement/open method returns, check cancellation.
3. On cancellation revoke/clear that exact pending tuple and throw.
4. Preserve all retirement/epoch state.
5. Add only this test identity to unit, coverage, and validator mirrors, moving
   all three from `61` to `62`; fail the task if the `G2-A` baseline or Task 3
   identities are absent.
6. Strengthen `testBeginAuthSessionCommitFacadeRemainsNonthrowing` to assert
   the facade body retains the existing `try?` plus `?? 0` mapping; no facade
   injection seam or public signature change is needed.

**REFACTOR/NEIGHBORS**

- Record whether the GREEN needs a bounded helper refactor; if not, record
  `no refactor needed`. Keep broad clear for close/newer-login paths.
- Run the queued-transition and close-before-retirement tests to prove earlier
  cancellation/close ordering did not move.
- Commit only the five Task 1 paths with message
  `fix: revoke cancelled iOS login publication`, then obtain independent review
  of that root SHA before any later iOS write.

### Task 2: Android cancelled begin revokes publication authority

**Files**

- Modify:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Mirror:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Mirror:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**RED**

1. Strengthen
   `cancellation during login retirement still opens cleared next epoch`.
2. Set an `AtomicReference<Long?>` only on the line after begin returns in the
   same coroutine.
3. Cancel after `BlockingRetireUserSessionStore.retireStarted`, release, and
   assert native cancellation plus an unset post-call sentinel.
4. Preserve existing cleared-store and epoch-1 assertions.
5. Query the retired generation from the store and assert a commit with it is
   rejected. Current RED is that the leaked pending generation commits.

**GREEN**

1. Capture the exact record published by the non-cancellable retirement.
2. Check the original caller before return.
3. If cancelled, clear only that exact record and throw the native exception.
4. Do not change cancellable transition-mutex acquisition.
5. Add only the strengthened begin identity to both required mirrors and move
   the exact Android app count from `79` to `80`.

**REFACTOR/NEIGHBORS**

- Record `no refactor needed` or perform only a bounded private-helper cleanup,
  then rerun the focused begin test and sign-out/concurrent-login neighbors.
- Commit only the four Task 2 paths with message
  `fix: revoke cancelled Android login publication`, then obtain independent
  review of that Android root SHA before any later Android app write.

### Task 3: iOS commit cancellation-aware store admission

**Files**

- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Mirror: `Scripts/run-network-unit-tests.sh`
- Mirror: `Scripts/run-network-coverage.sh`
- Mirror: `Scripts/validate-network-ci-config.rb`

**RED 1: uncontended pre-cancel**

1. Add `testPrecancelledAuthSessionCommitRejectsStoreAdmission`.
2. Create exact pending G, run commit in a task that cancels itself before the
   call, and record the returned Boolean.
3. Assert `false`, no token, unchanged generation from G, `loginRequired ==
   true`, and retry with G is also `false`.
4. Current RED is `true` with a stored token.

**RED 2: cancellation at the pre-store hook**

1. Add
   `testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit`.
2. Gate `beforeAuthSessionCommitUserCoreUpdateForTesting`, prove arrival,
   cancel, release, and assert the same no-write/retry-rejected state.
3. Current RED is `true` with a stored token.

**RED 3: cancellation after admission**

1. Add
   `testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce`.
2. Gate `afterAuthSessionCommitUserCoreUpdateForTesting`, prove store mutation,
   cancel, release, and assert the call returns `true`.
3. Assert exact token, generation `G + 1`, `loginRequired == false`, and second
   commit with G returns `false` without another generation change.
4. This is an inverse control and may already pass partly; it becomes the guard
   for non-cancellable bookkeeping.

**GREEN**

1. Add login-specific cancellation-aware authorization entry.
2. Use it only in the login token store overload.
3. On recorded pre-admission cancellation, exact-clear pending and return
   `false`.
4. After admission, do not add cancellation checks; finish authorization and
   exact pending consumption.
5. Register all three identities in unit, coverage, and canonical validator
   mirrors, moving the `G2-A`-repaired app sets from `58` to `61`.

**REFACTOR/NEIGHBORS**

- Record `no refactor needed` or perform only a bounded authorization-helper
  cleanup. Run existing close-before, close-after, suspended-newer-login, stale-login,
  and successful-login controls.
- Commit only the six Task 3 paths with message
  `fix: admit iOS login commits before durable write`, then obtain independent
  review of that root SHA before Task 1.

### Task 4: Android commit cancellation-aware store admission

**Files**

- Modify:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Mirror:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Mirror:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**RED 1: uncontended `UNDISPATCHED` pre-cancel**

1. Add `pre-cancelled login commit rejects uncontended store admission`.
2. Create exact G, start `async(start = CoroutineStart.UNDISPATCHED)`, cancel
   its own Job immediately before commit, and set an `AtomicBoolean` only after
   the call.
3. Assert native `CancellationException`, post-call sentinel `false`, no token,
   unchanged generation, `loginRequired == true`, and retry G rejected.
4. Current RED is that both mutexes use the fast path, write succeeds, and the
   same-coroutine sentinel becomes `true` even though `Deferred.await()` later
   throws.

**RED 2: cancellation at pre-store hook**

1. Add
   `login commit cancellation before store admission revokes pending generation`.
2. Use the new before-store hook with an arrival `CompletableDeferred` and a
   release wait inside `withContext(NonCancellable)`.
3. Prove arrival, cancel, release, then assert native cancellation, no write,
   and retry G rejected.

**RED 3: cancellation after store admission**

1. Add
   `login commit cancellation after store admission completes exactly once`.
2. Gate the new post-store hook inside the admitted non-cancellable section.
3. Prove the token write occurred, cancel, release, and set a same-coroutine
   result sentinel after the call.
4. Assert returned `true`, exact token, generation `G + 1`, login not required,
   retry G rejected, and no second generation change.

**GREEN**

1. Capture the original caller context before entering `NonCancellable`.
2. Run serialized validation/store/bookkeeping non-cancellably.
3. Pass a `LoginCommitStoreWriteAuthorization` that checks the captured caller
   context under the existing close fence immediately before `action()`.
4. Catch the explicit pre-admission `CancellationException`, exact-clear the
   pending record, and rethrow it.
5. On successful admission, finish the store call, post-store hook, and pending
   consumption before returning `true`.
6. Register only the three commit identities and update the smoke mirror count
   from `76` to `79`; Task 2 later adds the begin identity and reaches `80`.

**REFACTOR/NEIGHBORS**

- Record `no refactor needed` or perform only a bounded private authorization
  cleanup. Run existing close-before-login-store, stale-login, concurrent-login,
  retired-refresh-versus-login, and successful seed controls.
- Commit only the four Task 4 paths with message
  `fix: admit Android login commits before durable write`, then obtain
  independent review of that Android root SHA before Task 2.

### Task 5: parity and gate verification

1. Compare the two state-transition matrices; allow only native result-shape
   differences (`0`/`false` versus `CancellationException`).
2. Confirm no public signatures, package interfaces, fixtures, or network
   package gitlinks changed.
3. Run exact required registry/mirror controls.
4. Run full app-networking suites only after focused RED/GREEN evidence is
   captured.
5. Confirm all four task SHAs and their independent reviews are clean before
   running this serialized parity gate; Task 5 does not replace per-task review.

## Focused Commands

### iOS environment

The available booted simulator is `iPhone 17 Pro Max` with UDID
`B3796429-F021-4484-B73F-97E53AC80A67`. Xcode is 26.6 and Swift is 6.3.3.

Use this command shape for one XCTest:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=B3796429-F021-4484-B73F-97E53AC80A67' \
  -only-testing:MavioTests/NetworkWiringTests/testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO
```

Run all four new iOS tests together:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=B3796429-F021-4484-B73F-97E53AC80A67' \
  -only-testing:MavioTests/NetworkWiringTests/testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement \
  -only-testing:MavioTests/NetworkWiringTests/testPrecancelledAuthSessionCommitRejectsStoreAdmission \
  -only-testing:MavioTests/NetworkWiringTests/testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit \
  -only-testing:MavioTests/NetworkWiringTests/testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO
```

Run the focused neighboring iOS controls:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=B3796429-F021-4484-B73F-97E53AC80A67' \
  -only-testing:MavioTests/NetworkWiringTests/testCancelledQueuedAuthSessionTransitionDoesNotRetireNextEpoch \
  -only-testing:MavioTests/NetworkWiringTests/testCancelledTransitionAfterWaiterHandoffReleasesTransitionPermit \
  -only-testing:MavioTests/NetworkWiringTests/testCloseBeforeAuthSessionCommitWriteBoundaryRevokesPendingCommit \
  -only-testing:MavioTests/NetworkWiringTests/testCloseAfterAuthSessionCommitWriteBoundaryPreservesSuccessfulResult \
  -only-testing:MavioTests/NetworkWiringTests/testSuspendedAuthSessionCommitDoesNotConsumeNewerPendingCommit \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO
```

Run the complete target and local gate mirrors:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=B3796429-F021-4484-B73F-97E53AC80A67' \
  -only-testing:MavioTests/NetworkWiringTests \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO

ruby Scripts/validate-network-ci-config.rb

MAVIO_SKIP_ANDROID=1 \
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=B3796429-F021-4484-B73F-97E53AC80A67' \
bash Scripts/run-network-unit-tests.sh
```

Do not represent `MAVIO_SKIP_ANDROID=1` as a full cross-platform gate; it is an
iOS-only local check. The strict final gate must run both platforms without
skip variables.

### Android environment

Plain `java` is not configured in the shell. Use the installed Android Studio
JBR at `/Applications/Android Studio.app/Contents/jbr/Contents/Home` (Java
21.0.10). The root wrapper reports Gradle 9.4.1.

Run the strengthened begin test:

```bash
export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
export PATH="$JAVA_HOME/bin:$PATH"
./gradlew --no-daemon --dependency-verification strict --max-workers=1 \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.cancellation during login retirement still opens cleared next epoch' \
  --rerun-tasks
```

Run the three commit tests:

```bash
export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
export PATH="$JAVA_HOME/bin:$PATH"
./gradlew --no-daemon --dependency-verification strict --max-workers=1 \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.pre-cancelled login commit rejects uncontended store admission' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.login commit cancellation before store admission revokes pending generation' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.login commit cancellation after store admission completes exactly once' \
  --rerun-tasks
```

Run neighboring Android controls:

```bash
export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
export PATH="$JAVA_HOME/bin:$PATH"
./gradlew --no-daemon --dependency-verification strict --max-workers=1 \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.close rejects pending login commit before user core write boundary' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.close before login commit store boundary rejects token write' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.stale app auth session commit does not overwrite newer token' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.concurrent login begins authorize only newest epoch commit' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.retired refresh scope commit cannot overwrite new login' \
  --rerun-tasks
```

Run Android registry and full module checks:

```bash
export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
export PATH="$JAVA_HOME/bin:$PATH"
./gradlew --no-daemon --dependency-verification strict --max-workers=1 \
  :mavio-app-networking:requiredAppNetworkingTests \
  :mavio-app-networking:test \
  :mavio-app-networking:check \
  --rerun-tasks
```

Until the separate P1 `NO-SOURCE` guardrail task lands, inspect the Gradle
outcome and test result XML; a successful `NO-SOURCE` required task is not
acceptable evidence.

## Expected RED And GREEN Evidence

| Slice | RED on current production | GREEN invariant |
| --- | --- | --- |
| iOS cancelled begin | Begin returns nonzero G; commit with G succeeds | Direct begin throws; facade mapping remains 0; G cannot commit; epoch stays open |
| Android cancelled begin | Await throws but latent pending G can still commit | Same-coroutine post-call sentinel unset; latent G rejected; epoch stays open |
| iOS pre-admission commit | Cancelled task returns true and writes token | Returns false; no mutation; exact pending consumed |
| Android uncontended pre-admission commit | Fast-path locks write token and execute post-call code | Native cancellation; no post-call code; no mutation; exact pending consumed |
| iOS/Android post-admission commit | Existing behavior may partly pass | Token/generation/bookkeeping complete exactly once; retry rejected |

Record the exact failing assertion, not merely a nonzero process exit. A test
error caused by a bad hook, timeout, or malformed filter is not valid RED.

## Non-Goals And Risks To Guard

- Do not change public facade signatures or add a new app-facing type.
- Do not move login cancellation policy into `MavioNetwork`; this is app store
  coordination in `AppAuthSessionCoordinator`/`UserCore`.
- Do not make iOS retirement cancellation-aware at the shared authorization
  method; login retirement remains durable once its existing boundary is
  entered.
- Do not make Android queued transition acquisition non-cancellable.
- Do not replace exact pending comparison with unconditional clearing; that can
  consume a newer login's authorization after actor/coroutine suspension.
- Do not check cancellation after an admitted write; that can report failure
  while the token is durable.
- Do not release the Android transition mutex around the admitted store write;
  newer-login ordering currently depends on it.
- Do not add dependencies, fixtures, or package gitlink changes.
- Do not fold the separate Android `NO-SOURCE` guardrail implementation into
  this production slice, though the required task's result must be inspected.

## Completion Checklist

- [ ] Four deterministic iOS tests executed: all behavior-changing tests show
      their expected RED assertions and the post-admission inverse control is
      recorded as a baseline control if already green.
- [ ] Four deterministic Android identities (one strengthened, three new)
      executed: behavior-changing tests show their expected RED assertions and
      the post-admission inverse control is recorded if already green.
- [ ] iOS begin cancellation revokes exact pending state and preserves epoch.
- [ ] Android begin cancellation revokes exact pending state and blocks
      same-coroutine publication.
- [ ] iOS pre-admission commit returns `false`, writes nothing, and consumes G.
- [ ] Android pre-admission commit throws native cancellation, writes nothing,
      and consumes G on the uncontended fast path and gated path.
- [ ] Both post-admission controls prove exactly-once durable mutation and
      bookkeeping.
- [ ] Existing close-before, close-after, stale-generation, and newer-login
      controls remain green.
- [ ] iOS unit, coverage, and validator mirrors contain the same 62 app test
      identities.
- [ ] Android required registry and smoke mirror contain the same 80 total
      identities.
- [ ] Focused suites, complete app suites, registry gates, and `git diff
      --check` pass in both roots.
- [ ] Independent spec-compliance and code-quality reviews report no unresolved
      findings.
