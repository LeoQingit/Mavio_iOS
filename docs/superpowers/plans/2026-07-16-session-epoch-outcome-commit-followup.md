# Session Epoch Outcome Commit Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development` to implement this plan task-by-task.
> Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give every delivered request outcome a controller-owned epoch
linearization point even while inherited or detached borrows keep the shared
lifetime open.

**Architecture:** Reuse the existing lease activity-check SPI as the outcome
commit operation. Concrete app leases validate admission, registry identity,
epoch, and lease state under the session controller lock; final lifetime
`finish()` remains independent cleanup after all borrows drain. Remove the
first correction's post-settlement rejection because outcome-commit-first is
now the approved delivery rule.

**Tech Stack:** Swift 6, XCTest, `NSLock`, Kotlin/JVM 17,
kotlinx-coroutines 1.9.0, kotlin.test, `ReentrantLock`, Gradle.

## Global Constraints

- Outcome commit and transition compete under the session epoch controller
  lock: commit-first may deliver; transition-first must cancel.
- Final lifetime `finish()` remains delayed until all inherited or detached
  borrows drain and remains the lease-registration cleanup point.
- The only nested lock order is controller lock followed by lease state lock.
- Never invoke a Swift cancellation closure or Android `Job.cancel` while
  holding the controller or lease lock.
- A failed outcome commit synchronously publishes retained retirement after
  releasing locks so authoritative-failure arbitration sees retirement.
- Caller cancellation remains earlier than epoch cancellation; Android fatal
  VM errors remain earlier than both.
- Preserve detached-child lifetime, late cancellation registration,
  idempotence, transition/close behavior, and shared session-epoch fixtures.
- Add no public or stable SPI signature, dependency, queue, actor, coroutine
  scope, or acknowledgement state machine.
- The existing `AppNetworkEnvironmentProvider.swift` 76% per-file coverage
  result is an approved exclusion and does not block this issue.
- Do not stage, rewrite, or revert the 18 unrelated dirty iOS documentation
  files.

---

### Task 1: iOS controller-owned outcome commit

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/SessionEpochController.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`
- Advance: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`

**Interfaces:**

- Consumes: unchanged `NetworkRequestEpochLease.checkActive()` and `finish()`.
- Produces: private controller-backed activity validation; no SPI change.

- [ ] **Step 1: Write the controller transition-first RED**

Add a mirrored test named
`testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed`.
Acquire and retain a lease without finishing it, pause transition in
`afterClosingAdmissionBeforeRetiringLeasesForTesting`, and start the activity
check on a global queue with an explicit start handshake:

```swift
let commitStarted = DispatchSemaphore(value: 0)
let commitCompleted = DispatchSemaphore(value: 0)
let commitRejected = DispatchSemaphore(value: 0)

DispatchQueue.global().async {
    commitStarted.signal()
    do {
        try lease.checkActive()
    } catch is CancellationError {
        commitRejected.signal()
    } catch {}
    commitCompleted.signal()
}

XCTAssertEqual(commitStarted.wait(timeout: .now() + 1), .success)
XCTAssertEqual(commitCompleted.wait(timeout: .now() + 0.1), .timedOut)
releaseTransition.signal()
XCTAssertEqual(commitCompleted.wait(timeout: .now() + 1), .success)
XCTAssertEqual(commitRejected.wait(timeout: .now() + 1), .success)
```

The retained lease represents a lifetime whose detached child still owns a
borrow. Run the focused wiring phase. Expected RED against `fa4270b`: the
negative probe observes `.success` because `checkActive()` uses only the lease
lock and does not block behind transition.

- [ ] **Step 2: Write the commit-first inverse control**

Add `testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed`:

```swift
let controller = SessionEpochController()
let lease = try controller.acquireNetworkRequestEpochLease()

XCTAssertNoThrow(try lease.checkActive())
_ = controller.beginTransition()

XCTAssertThrowsError(try lease.checkActive())
lease.finish()
XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
```

The first check is the committed parent outcome; the retained lease remains
available for transition to retire until the detached lifetime drains.

- [ ] **Step 3: Implement controller-backed activity validation**

Give `SessionEpochLease` a throwing controller callback alongside
`requestFinish`:

```swift
private let requestCheckActive: @Sendable (SessionEpochLease) throws -> Void

func checkActive() throws {
    do {
        try requestCheckActive(self)
    } catch {
        publishRetirementIfNeeded()
        throw error
    }
}

private func publishRetirementIfNeeded() {
    let cancellation: (@Sendable () -> Void)? = lock.withLock {
        guard case .retired(let cancellation) = state else { return nil }
        return cancellation
    }
    cancellation?()
}
```

Create each lease with weak controller callbacks. Add this controller method:

```swift
private func checkLeaseActive(id: UUID, lease: SessionEpochLease) throws {
    try lock.withLock {
        guard case .open(let epoch) = state,
              epoch == lease.epoch,
              leases[id] === lease,
              lease.isActiveUnderControllerLock else {
            throw CancellationError()
        }
    }
}
```

`isActiveUnderControllerLock` takes only the lease lock. Reuse
`publishRetirementIfNeeded()` from losing `finish()` after the controller
callback returns. No callback runs under either lock.

- [ ] **Step 4: Replace the obsolete finish-time result rule in the package**

Rename
`testRefreshSuccessIsRejectedWhenLeaseRetiresSynchronouslyFromFinish` to
`testRefreshSuccessCommittedBeforeFinishTimeRetirementIsDelivered` and assert
that `refreshTokenIfNeeded()` returns `"stale-token"`. Run it before production
changes. Expected RED against `f897708`: the post-settlement retirement fence
throws `CancellationError`.

In `performWithNetworkRequestEpochLease`, retain both final `lease.checkActive()`
calls at the success/error outcome boundary, close/release the lifetime, and
remove only this obsolete block:

```swift
if lifetime.retirementEvidence.wasRetired {
    throw CancellationError()
}
```

Caller `Task.checkCancellation()` remains before outcome delivery. Keep
`testEscapedChildBorrowKeepsLeaseFencedUntilChildFinishes` unchanged and add it
to the exact package required filter; it is the production proof that parent
commit may precede final lifetime drain.

- [ ] **Step 5: Synchronize exact iOS gate identities and run GREEN**

Replace the old finish-time test identity with the renamed identity in
`run-network-unit-tests.sh`. Add both new `NetworkWiringTests` identities to the
unit and coverage maps. Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter NetworkRequestEpochLeaseTests

cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-unit-tests.sh \
  __run_phase phase_ios_app_network_wiring_tests
```

Expected: package class and all app wiring tests pass; exact required
identities are observed.

- [ ] **Step 6: Commit in dependency order**

Commit package source/test first:

```bash
git -C Packages/MavioNetwork add \
  Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift \
  Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift
git -C Packages/MavioNetwork commit -m "fix: linearize iOS epoch outcome commit"
```

Then commit root app/test/maps and the package gitlink only:

```bash
git add Mavio/Networking/SessionEpochController.swift \
  MavioTests/NetworkWiringTests.swift \
  Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh \
  Packages/MavioNetwork
git commit -m "fix: commit iOS outcomes under session epoch lock"
```

Never stage the unrelated dirty docs.

---

### Task 2: Android controller-owned outcome commit

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/SessionEpochController.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/SessionEpochControllerTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Advance: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

**Interfaces:**

- Consumes: unchanged `NetworkRequestEpochLease.ensureActive()` and `finish()`.
- Produces: private controller-backed activity validation; no internal API
  signature change.

- [ ] **Step 1: Write mirrored transition-first and commit-first tests**

Add
``transition linearizes before outcome commit while lease remains borrowed``
and
``outcome commit linearizes before later transition while lease remains borrowed``
to `SessionEpochControllerTest`. Use `CountDownLatch` for transition entry,
release, commit start, and commit completion. The transition-first test must
assert the commit cannot complete during the 100 ms probe and then must observe
`CancellationException` after release.

Run the focused test against `f24170e`. Expected RED: commit completes during
the pause because `ensureActive()` uses only the lease lock.

- [ ] **Step 2: Implement mirrored controller-backed validation**

Pass both callbacks when constructing `SessionEpochLease`:

```kotlin
val lease = SessionEpochLease(
    epoch = openState.epoch,
    requestEnsureActive = { candidate -> ensureLeaseActive(id, candidate) },
    requestFinish = { candidate -> finishLease(id, candidate) }
)
```

Validate under the controller lock:

```kotlin
private fun ensureLeaseActive(id: Long, lease: SessionEpochLease) {
    lock.withLock {
        val open = state as? AdmissionState.Open
        if (open?.epoch != lease.epoch ||
            leases[id] !== lease ||
            !lease.isActiveUnderControllerLock
        ) {
            throw CancellationException("Session epoch retired.")
        }
    }
}
```

The lease implementation delegates without holding its lock. If validation
throws, read the retained retired Job under the lease lock, cancel it after
unlock, then rethrow. Reuse that same private publication helper from losing
`finish()`.

- [ ] **Step 3: Move Android outcome commit before lifetime release**

Rename
``refresh success is rejected when lease retires synchronously from finish``
to
``refresh success committed before finish time retirement is delivered`` and
expect `"token"`/the configured token rather than `CancellationException`.
Expected RED against `e4957f5`: the current post-release `isRetired()` check
rejects the committed result.

For both owned and inherited branches in `withRequestEpoch`, capture the
operation outcome before `borrow.finish()`/`epoch.releaseOwner()`, preserve a
fatal failure immediately, then perform the outcome commit:

```kotlin
val outcome = runCatching {
    withContext(epoch + authoritativeFailure) {
        operation(epoch.lease)
    }
}
outcome.exceptionOrNull()?.fatalErrorOrNull()?.let { throw it }
currentCoroutineContext().ensureActive()
epoch.lease.ensureActive()
outcome.getOrThrow()
```

Keep borrow and owner release in `finally`. Remove the success-path
post-release `epoch.isRetired()` fence. In the outer catch, keep fatal first;
when controller-backed `ensureActive()` synchronously retires the lifetime,
the existing authoritative-failure and epoch-cancellation branch continues to
use `heldEpoch.isRetired()`. Caller `currentContext.ensureActive()` remains
dominant.

Keep
``detached child POST remains cancellable after parent request completes``
unchanged and required; it proves commit can occur while final finish remains
deferred.

- [ ] **Step 4: Synchronize Android required maps and run GREEN**

Replace the renamed network identity in `mavio-network/build.gradle.kts` and
`NetworkGradleSmokeTest.kt`. Add both app identities to
`mavio-app-networking/build.gradle.kts` and its smoke mirror; increase exact
counts by two only after confirming the set sizes.

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test --tests 'com.mavio.network.NetworkRequestEpochLeaseTest' \
  :mavio-network:requiredNetworkTests \
  :mavio-app-networking:test --tests 'com.mavio.app.networking.SessionEpochControllerTest' \
  :mavio-app-networking:requiredAppNetworkingTests
```

Expected: both test classes pass and every required identity is observed with
zero failures or skips.

- [ ] **Step 5: Commit in dependency order**

Commit Android network first, then root app/tests/maps and the network gitlink:

```bash
git -C mavio-network add \
  src/main/kotlin/com/mavio/network/core/NetworkClient.kt \
  src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt \
  build.gradle.kts \
  src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt
git -C mavio-network commit -m "fix: linearize Android epoch outcome commit"

git add \
  mavio-app-networking/src/main/kotlin/com/mavio/app/networking/SessionEpochController.kt \
  mavio-app-networking/src/test/kotlin/com/mavio/app/networking/SessionEpochControllerTest.kt \
  mavio-app-networking/build.gradle.kts \
  mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt \
  mavio-network
git commit -m "fix: commit Android outcomes under session epoch lock"
```

---

### Task 3: Independent review, full gates, and issue closure

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-16-session-epoch-finish-transition-linearization.md`
- Review: all Task 1 and Task 2 base-to-head diffs.

**Interfaces:**

- Consumes: reviewed iOS and Android outcome-commit commits.
- Produces: no unresolved Critical/Important findings and a complete issue.

- [ ] **Step 1: Run independent platform reviews**

Review iOS and Android independently. Each reviewer must trace commit-first,
transition-first, detached borrow survival, success and ordinary error paths,
caller/fatal/authoritative precedence, lock order, synchronous retirement
publication, late registration, and required-test mirrors. Resolve every
Critical/Important finding through one TDD fix worker and re-review.

- [ ] **Step 2: Run complete gates**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-unit-tests.sh
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-coverage.sh

cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test :mavio-network:requiredNetworkTests \
  :mavio-app-networking:test \
  :mavio-app-networking:requiredAppNetworkingTests \
  :mavio-app-networking:check
```

The iOS coverage command may exit 1 only for the unchanged approved
`AppNetworkEnvironmentProvider.swift` 76% per-file exclusion. All test phases,
new exact identities, package coverage, and overall app coverage must still
pass. Any other failure blocks closure.

- [ ] **Step 3: Re-run shared session epoch fixture consumers**

```bash
swift test --package-path Packages/MavioNetwork \
  --filter SessionEpochContractFixtureTests

JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test \
  --tests 'com.mavio.network.SessionEpochContractFixtureTest'
```

Expected: both consumers pass without fixture changes.

- [ ] **Step 4: Close the issue and clean task-only metadata**

Set the issue to complete with exact RED/GREEN commands, commit SHAs, review
verdicts, and the approved coverage exclusion. Commit only that issue file.
Delete only the integrated task branch `codex/task-1-ios-session-epoch`; leave
all unrelated branches and worktrees untouched. Confirm all four repositories
are clean except the 18 pre-existing iOS documentation changes.
