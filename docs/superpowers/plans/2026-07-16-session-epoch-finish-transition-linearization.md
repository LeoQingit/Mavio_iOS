# Session Epoch Finish/Transition Linearization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development` to implement this plan task-by-task.
> Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make request-lease finish and session transition share one
controller-owned linearization point on iOS and Android so a transition-winning
old request cannot return a result.

**Architecture:** Keep the current controller, lease, and native cancellation
types. Route lease finish through the controller lock; mark leases retired
under that same lock, collect cancellation work, and invoke it only after
unlocking. iOS and Android are independent implementation tasks with mirrored
observable tests and required-gate registration.

**Tech Stack:** Swift 6, XCTest, `NSLock`, Kotlin/JVM 17,
kotlinx-coroutines 1.9.0, kotlin.test, `ReentrantLock`, Gradle.

## Global Constraints

- Ordering model A is binding: finish-first succeeds; transition-first retires
  the lease and makes later finish a no-op.
- The only lock order is controller lock followed by lease state lock.
- Never invoke a cancellation closure or `Job.cancel` while holding the
  controller or lease lock.
- Session transition must not wait for old requests to drain.
- Preserve late cancellation registration, idempotent finish, stale transition,
  close, epoch reopening, native cancellation identity, and existing epoch
  fixture behavior.
- Add no public or stable SPI API, dependency, queue, actor, coroutine scope, or
  result-delivery acknowledgement state machine.
- Do not modify upload progress, token generation, refresh/retry policy,
  timeout policy, URL/host/path/baseURL validation, logging, TLS, response-body
  retention, GitHub configuration, or any other accepted/deferred topic.
- Do not stage, rewrite, or revert unrelated dirty documentation in the iOS
  root worktree.

---

### Task 1: iOS controller-owned lease settlement

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/SessionEpochController.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`

**Interfaces:**

- Consumes: `NetworkRequestEpochLease.finish()`,
  `NetworkRequestEpochLease.installCancellation(_:)`, and the existing
  `SessionEpochController.beginTransition()/close()` API.
- Produces: controller-linearized private lease settlement, the internal
  `afterClosingAdmissionBeforeRetiringLeasesForTesting` barrier, and exact
  required XCTest identity registration.

- [ ] **Step 1: Add the deterministic race test before changing settlement**

Add this test to `NetworkWiringTests` using global dispatch queues so the test
does not block Swift's cooperative executor:

```swift
func testTransitionLinearizesBeforeConcurrentLeaseFinish() throws {
    let transitionEntered = DispatchSemaphore(value: 0)
    let releaseTransition = DispatchSemaphore(value: 0)
    let transitionCompleted = DispatchSemaphore(value: 0)
    let finishCompleted = DispatchSemaphore(value: 0)
    let cancellationObserved = DispatchSemaphore(value: 0)
    let controller = SessionEpochController(
        afterClosingAdmissionBeforeRetiringLeasesForTesting: {
            transitionEntered.signal()
            releaseTransition.wait()
        }
    )
    let lease = try controller.acquireNetworkRequestEpochLease()
    lease.installCancellation { cancellationObserved.signal() }

    DispatchQueue.global().async {
        _ = controller.beginTransition()
        transitionCompleted.signal()
    }
    XCTAssertEqual(transitionEntered.wait(timeout: .now() + 1), .success)

    DispatchQueue.global().async {
        lease.finish()
        finishCompleted.signal()
    }
    XCTAssertEqual(finishCompleted.wait(timeout: .now() + 0.1), .timedOut)

    releaseTransition.signal()
    XCTAssertEqual(transitionCompleted.wait(timeout: .now() + 1), .success)
    XCTAssertEqual(finishCompleted.wait(timeout: .now() + 1), .success)
    XCTAssertEqual(cancellationObserved.wait(timeout: .now() + 1), .success)
    XCTAssertThrowsError(try lease.checkActive())
    XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
}
```

- [ ] **Step 2: Run RED and establish the test seam in two stages**

First run the focused test. It must fail to compile because the testing
initializer does not exist:

```bash
bash Scripts/run-network-unit-tests.sh \
  __run_phase phase_ios_app_network_wiring_tests
```

This phase already resolves the repository's available simulator and runs
`NetworkWiringTests` serially. Expected first RED: missing initializer
argument.

Add only this internal stored hook and initializer to
`SessionEpochController`, and invoke the hook in the current outside-lock gap
immediately before `retiredLeases.forEach`:

```swift
private let afterClosingAdmissionBeforeRetiringLeasesForTesting: @Sendable () -> Void

init(
    afterClosingAdmissionBeforeRetiringLeasesForTesting: @escaping @Sendable () -> Void = {}
) {
    self.afterClosingAdmissionBeforeRetiringLeasesForTesting =
        afterClosingAdmissionBeforeRetiringLeasesForTesting
}
```

Rerun the focused test. Expected behavioral RED: `finishCompleted` is
`.success` during the 0.1 second probe because finish escapes through the
outside-lock retirement gap.

- [ ] **Step 3: Implement minimal controller-linearized settlement**

Change lease finish to call the controller without first taking the lease lock:

```swift
private enum State {
    case active(cancellation: (@Sendable () -> Void)?)
    case retired
    case finished
}

private let requestFinish: @Sendable (SessionEpochLease) -> Void

init(
    epoch: NetworkSessionEpoch,
    requestFinish: @escaping @Sendable (SessionEpochLease) -> Void
) {
    self.epoch = epoch
    self.requestFinish = requestFinish
    state = .active(cancellation: nil)
}

func finish() {
    requestFinish(self)
}

func markFinished() -> Bool {
    lock.withLock {
        guard case .active = state else { return false }
        state = .finished
        return true
    }
}

func markRetired() -> (@Sendable () -> Void)? {
    lock.withLock {
        guard case .active(let cancellation) = state else { return nil }
        state = .retired
        return cancellation
    }
}
```

Create each lease with an identity-checked weak controller callback and settle
it under the controller lock:

```swift
let lease = SessionEpochLease(epoch: epoch) { [weak self] lease in
    self?.finishLease(id: id, lease: lease)
}

private func finishLease(id: UUID, lease: SessionEpochLease) {
    lock.withLock {
        guard leases[id] === lease, lease.markFinished() else { return }
        leases.removeValue(forKey: id)
    }
}
```

In `beginTransition` and `close`, change admission state, invoke the testing
barrier, call `markRetired()`, and clear the registry while still holding the
controller lock. Return the collected cancellation closures and invoke them
after unlocking. Remove the old `removeLease` callback and any finish closure
stored inside the lease state.

- [ ] **Step 4: Add the inverse ordering control**

```swift
func testLeaseFinishLinearizesBeforeLaterTransition() throws {
    let controller = SessionEpochController()
    let lease = try controller.acquireNetworkRequestEpochLease()
    let cancellationObserved = DispatchSemaphore(value: 0)
    lease.installCancellation { cancellationObserved.signal() }

    lease.finish()
    _ = controller.beginTransition()

    XCTAssertEqual(cancellationObserved.wait(timeout: .now() + 0.1), .timedOut)
    XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
}
```

Run both focused tests plus the existing transition, late-registration, finish,
and close tests. Expected: all selected tests pass.

- [ ] **Step 5: Register exact iOS gate identities**

Add both names to the `NetworkWiringTests` required maps in
`run-network-unit-tests.sh` and `run-network-coverage.sh`:

```ruby
"testTransitionLinearizesBeforeConcurrentLeaseFinish()" => false,
"testLeaseFinishLinearizesBeforeLaterTransition()" => false,
```

Run:

```bash
bash -n Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-unit-tests.sh
```

Expected: shell syntax passes and the iOS app network wiring phase reports the
two new tests as passed.

- [ ] **Step 6: Commit only the iOS task files**

```bash
git diff --check -- Mavio/Networking/SessionEpochController.swift \
  MavioTests/NetworkWiringTests.swift \
  Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh
git add Mavio/Networking/SessionEpochController.swift \
  MavioTests/NetworkWiringTests.swift \
  Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh
git commit -m "fix: linearize iOS session epoch finish"
```

Report the initial behavioral RED, final GREEN commands, exact test results,
and commit SHA.

---

### Task 2: Android controller-owned lease settlement

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/SessionEpochController.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/SessionEpochControllerTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**Interfaces:**

- Consumes: `NetworkRequestEpochLease.finish()/register(Job)`,
  `SessionEpochController.beginTransition()/close()`, and the exact required
  test registry/mirror.
- Produces: controller-linearized private lease settlement, the internal
  transition barrier, and two mandatory test identities.

- [ ] **Step 1: Add the deterministic race test before settlement changes**

```kotlin
@Test
fun `transition linearizes before concurrent lease finish`() {
    val transitionEntered = CountDownLatch(1)
    val releaseTransition = CountDownLatch(1)
    val finishCompleted = CountDownLatch(1)
    val controller = SessionEpochController(
        afterClosingAdmissionBeforeRetiringLeasesForTesting = {
            transitionEntered.countDown()
            check(releaseTransition.await(1, TimeUnit.SECONDS))
        }
    )
    val lease = controller.acquireRequestEpochLease()
    val job = Job()
    lease.register(job)
    val executor = Executors.newFixedThreadPool(2)

    try {
        val transition = executor.submit<SessionEpochTransition> {
            controller.beginTransition()
        }
        assertTrue(transitionEntered.await(1, TimeUnit.SECONDS))
        val finish = executor.submit {
            lease.finish()
            finishCompleted.countDown()
        }
        assertFalse(finishCompleted.await(100, TimeUnit.MILLISECONDS))

        releaseTransition.countDown()
        transition.get(1, TimeUnit.SECONDS)
        finish.get(1, TimeUnit.SECONDS)
        assertTrue(job.isCancelled)
        assertFailsWith<CancellationException> { lease.ensureActive() }
        assertEquals(0, controller.activeLeaseCountForTesting)
    } finally {
        releaseTransition.countDown()
        executor.shutdownNow()
    }
}
```

- [ ] **Step 2: Run RED and establish the test seam in two stages**

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest.transition linearizes before concurrent lease finish'
```

Expected first RED: constructor argument does not exist. Add only a defaulted
internal hook and call it in the current outside-lock gap before
`retiredLeases.forEach`. Rerun. Expected behavioral RED: the 100 ms assertion
fails because finish completes before retirement.

- [ ] **Step 3: Implement minimal controller-linearized settlement**

Use the same structure as iOS:

```kotlin
private class SessionEpochLease(
    override val epoch: Long,
    private val requestFinish: (SessionEpochLease) -> Unit
) : NetworkRequestEpochLease {
    private sealed interface State {
        data class Active(val job: Job?) : State
        data object Retired : State
        data object Finished : State
    }

    override fun finish() = requestFinish(this)

    fun markFinished(): Boolean = lock.withLock {
        if (state !is State.Active) return@withLock false
        state = State.Finished
        true
    }

    fun markRetired(): Job? = lock.withLock {
        val activeState = state as? State.Active ?: return@withLock null
        state = State.Retired
        activeState.job
    }
}

private fun finishLease(id: Long, lease: SessionEpochLease) {
    lock.withLock {
        if (leases[id] !== lease || !lease.markFinished()) return
        leases.remove(id)
    }
}
```

Create the lease with `SessionEpochLease(openState.epoch) { lease ->
finishLease(id, lease) }`. In transition and close, change admission, invoke the
barrier, mark leases retired, and clear the registry under `lock.withLock`.
Cancel the collected Jobs after unlock with
`CancellationException("Session epoch retired.")`. Remove the old finish
closure from `State.Active` and remove `removeLease`.

- [ ] **Step 4: Add the inverse ordering control**

```kotlin
@Test
fun `lease finish linearizes before later transition`() {
    val controller = SessionEpochController()
    val lease = controller.acquireRequestEpochLease()
    val job = Job()
    lease.register(job)

    lease.finish()
    controller.beginTransition()

    assertFalse(job.isCancelled)
    assertEquals(0, controller.activeLeaseCountForTesting)
}
```

Run the whole `SessionEpochControllerTest`. Expected: all tests pass.

- [ ] **Step 5: Register and exactly mirror both Android tests**

Add these names under `SessionEpochControllerTest` in
`requiredAppNetworkingTests` and `ExpectedRequiredTestGroups`:

```kotlin
"transition linearizes before concurrent lease finish()",
"lease finish linearizes before later transition()",
```

Change `ExpectedRequiredIdentityCount` from `71` to `73`. Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest' \
  --tests 'com.mavio.app.networking.AppNetworkingGradleSmokeTest' \
  :mavio-app-networking:requiredAppNetworkingTests
```

Expected: controller tests, smoke mirror, and all 73 mandatory identities pass.

- [ ] **Step 6: Commit only the Android task files**

```bash
git diff --check -- mavio-app-networking
git add mavio-app-networking/src/main/kotlin/com/mavio/app/networking/SessionEpochController.kt \
  mavio-app-networking/src/test/kotlin/com/mavio/app/networking/SessionEpochControllerTest.kt \
  mavio-app-networking/build.gradle.kts \
  mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt
git commit -m "fix: linearize Android session epoch finish"
```

Report the initial behavioral RED, final GREEN commands, exact test results,
and commit SHA.

---

### Task 3: Independent task reviews

**Files:**

- Review only: Task 1 and Task 2 base-to-head diffs.
- Modify only through a returned TDD fix: the files owned by the corresponding
  task.

**Interfaces:**

- Consumes: the approved design, each task brief, implementation report, and
  exact base/head diff package.
- Produces: separate iOS and Android review reports with no unresolved P1/P2.

- [ ] **Step 1: Review iOS settlement independently**

Require the reviewer to trace both lock orders, finish-first and
transition-first outcomes, close behavior, weak ownership, cancellation outside
locks, test determinism, and both shell required-test maps.

- [ ] **Step 2: Review Android settlement independently**

Require the reviewer to trace controller/lease lock order, `Job.cancel`
placement, finish identity checking, closed-epoch behavior, executor cleanup,
test determinism, and exact registry/mirror counts.

- [ ] **Step 3: Resolve review findings through TDD**

For every Critical or Important finding, return the full finding list to one
fix worker for that platform. The worker must add or strengthen a failing test,
show RED, apply the minimal correction, rerun focused tests, and report the
commit. Re-review until both tasks have no unresolved P1/P2.

---

### Task 4: Dual-platform verification and issue closure

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-16-session-epoch-finish-transition-linearization.md`
- Verify: all Task 1 and Task 2 files.

**Interfaces:**

- Consumes: reviewed iOS and Android commits.
- Produces: complete gate evidence and a closed P1 issue.

- [ ] **Step 0: Correct the production lifetime settlement gap found by final review**

The controller-only tests are necessary but insufficient: both production
request-lifetime wrappers currently dismantle their last cancellation identity
before controller-owned `finish()` settles. Preserve ordering model A without
changing the lease SPI:

1. Add a deterministic controller test on each platform with a start handshake
   and an outside-lock cancellation barrier. It must prove that when transition
   wins, the losing `finish()` publishes the already-recorded retirement before
   `finish()` returns, even while transition's normal outside-lock cancellation
   loop is paused.
2. Add a production request-lifetime regression on each platform whose test
   lease retires synchronously from `finish()`. Against the current code a
   successful operation escapes; the intended RED is that success instead of
   cancellation.
3. Retain the native cancellation closure/Job in the retired lease state. After
   controller settlement returns, a losing `finish()` invokes that identity
   outside both locks. The transition path may invoke it again; cancellation
   must remain idempotent.
4. Settle the owned request lifetime before returning its operation outcome and
   perform a post-settlement retirement fence. If retirement won, deliver
   cancellation (subject to the existing authoritative-failure and caller-
   cancellation precedence); if finish won, preserve the original outcome.
5. Strengthen the original 100 ms negative probes with explicit worker-start
   handshakes so they cannot pass merely because the finish worker was never
   scheduled.

Run focused RED/GREEN tests in the iOS package and app target, and in the
Android network and app-networking modules. Register the new exact test
identities in every existing required-test map/mirror before running the full
gates below.

- [ ] **Step 1: Run complete Android app-networking gates**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:requiredAppNetworkingTests \
  :mavio-app-networking:test \
  :mavio-app-networking:check
```

Expected: `BUILD SUCCESSFUL`, required identities all executed, and coverage
verification passes.

- [ ] **Step 2: Run complete iOS network gates**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-unit-tests.sh
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-coverage.sh
```

Expected: both scripts exit 0; the app XCTest result guards observe both new
`NetworkWiringTests` identities.

- [ ] **Step 3: Re-run shared epoch contract consumers**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter SessionEpochContractFixtureTests

cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test \
  --tests 'com.mavio.network.SessionEpochContractFixtureTest'
```

Expected: both fixture consumers pass without fixture changes.

- [ ] **Step 4: Close the issue with exact evidence**

Set `Status: complete`, check every acceptance criterion, and add the iOS and
Android commit SHAs, RED observations, focused/full commands, test results, and
review outcomes to the issue. Stage only the issue file and commit:

```bash
git add docs/superpowers/issues/2026-07-16-session-epoch-finish-transition-linearization.md
git commit -m "docs: close session epoch finish race"
```

- [ ] **Step 5: Final worktree audit**

Run `git diff --check` and `git status --short` in the iOS root, iOS package,
Android root, and Android network module. Confirm that only pre-existing
user-owned documentation changes remain and that no agent worktree or temporary
branch is left behind.
