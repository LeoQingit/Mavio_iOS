# Project Audit P2 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the four adjudicated P2 runtime and governance findings while preserving public API and established cross-platform auth behavior.

**Architecture:** Android refresh cleanup gains private scope/flight ownership records so scoped and global drains consume the correct failures. The two governance fixes bind evidence to deterministic transport state and canonical fixture provenance without changing runtime network policy.

**Tech Stack:** Kotlin 2.x, kotlinx.coroutines, JUnit 5, Gradle Kotlin DSL, Bash, Ruby, SwiftPM.

## Global Constraints

- No public API changes.
- No shared contract fixture content changes.
- Plain cancellation remains exact cancellation; nested JVM fatal identity wins.
- Borrowed scoped drain never waits for or throws a sibling scope's failure.
- Global drain reports remaining failures once and retains bounded first-fatal-per-scope storage.
- No wall-clock delay or negative timeout may guard sign-out ordering.
- iOS gate phases override ambient fixture paths locally without removing direct loader override support.
- Existing user-authored dirty files in the iOS root must not be edited, staged, or reverted.
- Each implementation task must record RED and GREEN command output in its report.

---

### Task 1: Android Refresh Failure Ownership

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

**Interfaces:**
- Consumes: `TokenRefreshScope`, `TokenRefreshFlight`, `closeScopeAndDrainResult`, and `fatalErrorOrNull()`.
- Produces: private scope-aware settlement/fatal records; public signatures remain unchanged.

- [ ] **Step 1: Write deterministic failing scoped-drain tests**

Reuse the barriers from `fatal refresh error after last waiter cancellation is rethrown by drain`.
Add a test named:

```kotlin
fun `scoped drain waits for claimed fatal publication and owns exact failure`() = runTest
```

Use an explicit `TokenRefreshScope`. After `fatalClaimed` and
`afterFlightLifecycleRemoval`, start `closeScopeAndDrainResult(scope)` and
assert it is incomplete until `releaseFatalPublication`. Then assert the
exact fatal instance is thrown and a later global drain succeeds. Add a second
scope control proving its close completes without waiting for or consuming the
first scope's fatal.

- [ ] **Step 2: Write failing nested-fatal cancellation tests**

Add cause and suppressed placements using one exact `FatalTestError` inside a
top-level `CancellationException`. Assert exact fatal identity through:

```kotlin
coordinator.refresh(loader)
session.accessToken(AuthTokenRefreshPolicy.ForceRefresh)
```

Add a plain-cancellation control that asserts the exact cancellation instance,
one loader call, and successful later drain.

- [ ] **Step 3: Run RED tests**

Run:

```bash
./gradlew test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.scoped drain waits for claimed fatal publication and owns exact failure' --rerun-tasks
./gradlew test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.*fatal*nested*loader*cancellation*' --rerun-tasks
```

Expected: scoped drain completes too early and nested-fatal cases return
`CancellationException`; plain cancellation passes.

- [ ] **Step 4: Implement scope-aware ownership**

Use private records equivalent to:

```kotlin
private data class TokenRefreshPendingWaiterSettlementRecord(
    val scope: TokenRefreshScope,
    val flightID: Long,
    val completion: CompletableDeferred<Unit>
)

private data class TokenRefreshFatalFailureRecord(
    val scope: TokenRefreshScope,
    val flightID: Long,
    val failure: Error
)
```

Replace the unscoped settlement set with records and the single fatal field
with insertion-ordered first-fatal-per-scope storage. Capture scope and flight
ID in `startFlight` callbacks. Implement filtered helpers:

```kotlin
private suspend fun awaitPendingWaiterSettlements(scope: TokenRefreshScope? = null)
private suspend fun takeUnobservedFatalFailure(scope: TokenRefreshScope? = null): Error?
```

Scoped drain waits matching settlements after flight drain, removes and throws
its matching fatal, and leaves sibling records untouched. Global drain waits
and consumes all remaining records in insertion order, suppressing distinct
later-scope fatals on the first. Repeated fatals in one scope retain only the
first.

- [ ] **Step 5: Implement fatal-first cancellation classification**

Change the refresh-load cancellation branch to:

```kotlin
} catch (error: CancellationException) {
    error.fatalErrorOrNull()?.let { throw it }
    throw error
}
```

- [ ] **Step 6: Run GREEN and focused regressions**

Run the RED commands again, then:

```bash
./gradlew test --tests 'com.mavio.network.TokenRefreshCoordinatorTest' --rerun-tasks
```

Expected: all selected tests pass.

- [ ] **Step 7: Commit**

```bash
git add src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git commit -m "fix: preserve scoped refresh failure ownership"
```

---

### Task 2: Android Deterministic Sign-Out Guardrail

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**Interfaces:**
- Consumes: `SignOutResponseBarrierDispatcher` and `requiredAppNetworkingTests`.
- Produces: exact required identity `sign out retires local session before server response()`.

- [ ] **Step 1: Write a failing guardrail smoke test**

Add
`sign out retirement sentinel is barrier driven and exact required` to
`AppNetworkingGradleSmokeTest`. Parse the named test block in
`MavioAPIClientTest.kt` and assert it contains
`SignOutResponseBarrierDispatcher`, `requestArrived.await()`, and
`releaseResponse.countDown()`, does not contain `setHeadersDelay`, and that
`requiredAppNetworkingTests` contains the exact renamed identity.

- [ ] **Step 2: Run RED guardrail**

Run:

```bash
./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.AppNetworkingGradleSmokeTest.sign out retirement sentinel is barrier driven and exact required' --rerun-tasks
```

Expected: fail because the current test contains `setHeadersDelay`, lacks the
barrier, and is absent from the exact required registry.

- [ ] **Step 3: Replace the delay and register the exact identity**

Construct `SignOutResponseBarrierDispatcher(MockResponse().setResponseCode(204))`.
Start sign-out undispatched, await `requestArrived`, assert the DELETE target,
then assert token absence and login-required state before calling
`releaseResponse.countDown()`. Await sign-out and release the latch in
`finally`. Remove `setHeadersDelay` from this test. Rename it to
`sign out retires local session before server response`, add that exact name
with trailing `()` to `requiredAppNetworkingTests`, and update the existing
Android-local expected inventory.

- [ ] **Step 4: Run GREEN and required-task coverage**

Run:

```bash
./gradlew :mavio-app-networking:requiredAppNetworkingTests --rerun-tasks
./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.AppNetworkingGradleSmokeTest' --rerun-tasks
```

Expected: both tasks pass and the exact identity executes successfully.

- [ ] **Step 5: Commit**

```bash
git add mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt mavio-app-networking/build.gradle.kts mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt
git commit -m "test: require deterministic sign-out retirement"
```

---

### Task 3: iOS Canonical Fixture Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

**Interfaces:**
- Consumes: `IOS_REPO`, `phase_ios_package_tests`, and `phase_ios_package_coverage`.
- Produces: phase-local canonical `MAVIO_NETWORK_CONTRACT_FIXTURES` binding.

- [ ] **Step 1: Write failing validator probes**

Extend the fake `swift` executables used by validator behavior tests to append
`MAVIO_NETWORK_CONTRACT_FIXTURES` to a probe log on every invocation. Execute
both phases with:

```ruby
env: profile_env.merge(
  "MAVIO_NETWORK_CONTRACT_FIXTURES" => "/tmp/spoofed-fixtures",
  "G2A_FIXTURE_ENV_LOG" => fixture_log
)
```

Assert every recorded value equals the runner fixture's canonical
`$IOS_REPO/NetworkContractFixtures` path and that the caller's Ruby
environment remains spoofed after the subprocess returns.

- [ ] **Step 2: Run RED validator**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: fail because package test and coverage subprocesses still observe the
spoofed ambient fixture path.

- [ ] **Step 3: Bind canonical fixtures locally**

At the start of each package phase, declare and export a local variable:

```bash
local MAVIO_NETWORK_CONTRACT_FIXTURES="$IOS_REPO/NetworkContractFixtures"
export MAVIO_NETWORK_CONTRACT_FIXTURES
```

The unit-test phase binding must remain active through
`assert_ios_package_swift_tests_executed`; the coverage binding must cover
both coverage and `--show-codecov-path` invocations.

- [ ] **Step 4: Run GREEN validation**

Run:

```bash
bash -n Scripts/run-network-unit-tests.sh
bash -n Scripts/run-network-coverage.sh
ruby Scripts/validate-network-ci-config.rb
```

Expected: shell syntax succeeds and validator prints
`network CI configuration ok`.

- [ ] **Step 5: Commit**

```bash
git add Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh Scripts/validate-network-ci-config.rb
git commit -m "test: bind iOS gates to canonical fixtures"
```

---

### Task 4: Integration Verification and Issue Closure

**Files:**
- Modify: the three issue files referenced by this plan.

- [ ] **Step 1: Review every task diff**

For each task, compare its base commit to its task commit and require a fresh
task reviewer to approve spec compliance and code quality. Resolve all
Critical or Important findings before continuing.

- [ ] **Step 2: Run affected aggregate gates**

Run Android nested module tests, Android app-networking required tests, and the
iOS local validator. If environment permits, run the local network unit gate;
report any environment-only blocker explicitly.

- [ ] **Step 3: Mark issues complete**

Change each issue `Status:` to `completed` and add a short `Resolution:`
section naming the commit and passing verification commands.

- [ ] **Step 4: Commit issue closure**

```bash
git add docs/superpowers/issues/2026-07-18-android-refresh-failure-ownership.md docs/superpowers/issues/2026-07-18-android-signout-required-barrier.md docs/superpowers/issues/2026-07-18-ios-canonical-fixture-evidence.md
git commit -m "docs: close project audit P2 remediation issues"
```
