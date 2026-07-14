# Final Runtime Auth And Cancellation Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Repair the confirmed Android app-auth teardown/store races and the direct refresh failure-publication cancellation race found by the final runtime audit.

**Architecture:** Keep the network coordinator and app coordinator ownership boundaries explicit. The app owns its default refresh coordinator, uses a small owner-scoped synchronous store-write fence for close-sensitive login/cleanup writes, and applies the existing failure-gate generation check before post-close token publication. The network coordinator mirrors its existing success-publication cancellation fence on the ordinary failure path.

**Tech Stack:** Kotlin 2.2, kotlinx-coroutines 1.9, JUnit, coroutines-test, local Markdown issue tracker.

## Global Constraints

- Follow strict RED-GREEN-REFACTOR; production code must not change before the focused regression fails for the expected reason.
- Preserve the intentional rule that an exact-target refresh commit already authorized before close may finish after close.
- Login commits and terminal session cleanup must not mutate `UserCore` after the app coordinator's close boundary wins.
- The production-default `TokenRefreshCoordinator` is owned; explicitly injected coordinators remain borrowed unless tests opt in to ownership.
- Owned `closeAndDrain()` must await current and retired refresh scopes before closing owned refresh client/session resources.
- Do not change iOS code, public network APIs, retry/replay semantics, or any binding exclusion in the final review brief.
- Do not reset, clean, revert, or stage unrelated work; keep parent nested-repository pointers unstaged until integration.
- Each task receives independent specification and code-quality review before completion.

---

### Task 1: Linearize Android App Auth Teardown And Store Publication

**Files:**
- Modify: `../mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `../mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `../mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify only if the existing exact registry requires it: `../mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**Interfaces:**
- Produces: private `RefreshCoordinatorOwnership`, internal `UserSessionWriteAuthorization`, app-owned `AppAuthSessionStoreWriteFence`, and post-close failure-gate generation validation.
- Preserves: existing callback overloads for non-close-sensitive store callers and borrowed injected-coordinator behavior.

- [ ] **Step 1: Write four deterministic failing tests**

Add exact tests to `AppAuthSessionCoordinatorTest`:

```kotlin
@Test fun `close and drain waits for retired owned refresh coordinator scope`()
@Test fun `close before login commit store boundary rejects token write`()
@Test fun `close before terminal cleanup store boundary rejects login required write`()
@Test fun `closed authorized refresh rejects newer generation before return`()
```

Use latches/hooks, not delays. The first holds a retired scope's refresh loader through `closeAndDrain()` and surfaces its fatal. The next two pause immediately after store-boundary admission, close the coordinator, then assert no token/login-required mutation. The fourth closes after low-level refresh authorization, writes a newer token/generation, and asserts cancellation rather than replacement-token publication.

- [ ] **Step 2: Run focused tests and verify RED**

Run from `../mavio_android`:

```bash
./gradlew --no-daemon :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.close and drain waits for retired owned refresh coordinator scope' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.close before login commit store boundary rejects token write' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.close before terminal cleanup store boundary rejects login required write' \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest.closed authorized refresh rejects newer generation before return'
```

Expected: all four fail for their audited behavior, not compilation or timing.

- [ ] **Step 3: Add explicit refresh-coordinator ownership**

Use a nullable injected coordinator to derive ownership without changing production call sites:

```kotlin
private enum class RefreshCoordinatorOwnership { Owned, Borrowed }

val effectiveRefreshCoordinator = refreshCoordinator ?: TokenRefreshCoordinator()
val ownership = if (ownsRefreshCoordinator) {
    RefreshCoordinatorOwnership.Owned
} else {
    RefreshCoordinatorOwnership.Borrowed
}
```

Default `ownsRefreshCoordinator` to `refreshCoordinator == null`. Keep epoch sessions borrowed/scoped. Plain owned close invokes global `refreshCoordinator.close()`. Owned drain invokes global `refreshCoordinator.closeAndDrain()` and aggregates its failure before closing refresh client/session resources; borrowed drain remains scope-only.

- [ ] **Step 4: Add an owner-scoped store write fence**

In `UserCore.kt` add:

```kotlin
internal interface UserSessionWriteAuthorization {
    fun <T> withWriteBoundary(action: () -> T): T?
}
```

Add `UserSessionStore` overloads accepting this authorization for conditional token update and terminal clear. Under `UserCore.mutex`, validate generation and execute only the synchronous field mutation inside `withWriteBoundary`.

In the app coordinator add:

```kotlin
private class AppAuthSessionStoreWriteFence : UserSessionWriteAuthorization {
    private val lock = ReentrantLock()
    private var closed = false

    override fun <T> withWriteBoundary(action: () -> T): T? = lock.withLock {
        if (closed) null else action()
    }

    fun close() = lock.withLock { closed = true }
}
```

Close this fence before flipping app `closed`. Use it only for login commit and terminal refresh-failure cleanup; do not apply it to already-authorized refresh commits.

- [ ] **Step 5: Fence post-close authorized refresh publication by generation**

Make `ensureOpen(allowingCompletedAuthorizedCommit:)` return whether admission relied on the post-close allowance. Before any missing/current/replacement token branch, require:

```kotlin
if (allowedAfterClose &&
    context.failureReportGate?.isBoundToSession(scopeEpoch, snapshot.sessionGeneration) != true
) {
    throw CancellationException("App auth session coordinator is closed.")
}
```

Do not consume the completed refresh ID in this patch; the generation check is the minimal parity repair.

- [ ] **Step 6: Run GREEN and adjacent lifecycle controls**

```bash
./gradlew --no-daemon :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest'
```

Expected: all selected app tests pass, including existing authorized-refresh-through-close and borrowed injection controls.

- [ ] **Step 7: Commit Task 1 in the Android root repository**

```bash
git -C ../mavio_android add \
  mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt \
  mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt \
  mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt
git -C ../mavio_android commit -m "fix: linearize Android app auth teardown"
```

---

### Task 2: Make Cancellation Win After Failed Refresh Cleanup

**Files:**
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

**Interfaces:**
- Consumes: existing `beforeUnregisterWaiter` hook and success-path post-cleanup cancellation fence.
- Produces: identical cancellation precedence before ordinary failed-result publication.

- [ ] **Step 1: Write the failing direct-coordinator regression**

```kotlin
@Test
fun `cancellation during failed waiter cleanup suppresses failure publication`() = runTest {
    // Fail the refresh, block before waiter unregister, cancel the direct caller,
    // release cleanup, then prove its ordinary Unauthorized handler never runs.
}
```

Assert the caller completes with `CancellationException`, the ordinary failure handler flag stays false, and cleanup still completes.

- [ ] **Step 2: Verify RED**

```bash
./gradlew --no-daemon :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.cancellation during failed waiter cleanup suppresses failure publication'
```

Expected: FAIL because the caller observes/handles the ordinary refresh error before cancellation.

- [ ] **Step 3: Add the failure publication fence**

After failure-side non-cancellable waiter/map cleanup and before constructing `TokenRefreshFlightFailure`:

```kotlin
currentCoroutineContext().ensureActive()
```

Keep direct/wrapped fatal and cancellation taxonomy unchanged.

- [ ] **Step 4: Run GREEN and full coordinator controls**

```bash
./gradlew --no-daemon :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest'
```

- [ ] **Step 5: Commit Task 2 in the nested network repository**

```bash
git -C ../mavio_android/mavio-network add \
  src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt \
  src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git -C ../mavio_android/mavio-network commit -m "fix: fence Android refresh failure publication"
```

---

### Task 3: Integrate And Re-Review Auth/Cancellation Repairs

**Files:**
- Update: `docs/superpowers/issues/2026-07-14-android-app-auth-teardown-store-fences.md`
- Update: `docs/superpowers/issues/2026-07-14-android-failed-refresh-cleanup-cancellation.md`
- Stage parent `../mavio_android/mavio-network` pointer only after nested tests/review pass.

- [ ] **Step 1: Run Android full gates**

```bash
cd ../mavio_android
./gradlew --no-daemon :mavio-network:test :mavio-network:check \
  :mavio-app-networking:test :mavio-app-networking:check --rerun-tasks
```

- [ ] **Step 2: Run repository checks**

```bash
git -C ../mavio_android diff --check
git -C ../mavio_android/mavio-network diff --check
```

- [ ] **Step 3: Dispatch independent auth/concurrency and test-quality reviewers**

Resolve every Critical/Important finding before marking the issues complete.

- [ ] **Step 4: Commit issue closure and nested pointer integration**

```bash
git add docs/superpowers/issues/2026-07-14-android-app-auth-teardown-store-fences.md \
  docs/superpowers/issues/2026-07-14-android-failed-refresh-cleanup-cancellation.md
git commit -m "docs: close Android final runtime findings"
git -C ../mavio_android add mavio-network
git -C ../mavio_android commit -m "chore: integrate Android runtime hardening"
```

