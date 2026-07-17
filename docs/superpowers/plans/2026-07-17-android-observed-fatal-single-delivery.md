# Android Observed Fatal Single-Delivery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prevent a later Android auth drain from redelivering a fatal refresh result already consumed by a waiter while preserving unobserved and cleanup-failure delivery.

**Architecture:** Keep lifecycle waiting unchanged and narrow only normal drain failure ownership. `drainFailure` remains first-priority; a lock-held `didObserveResult` snapshot at drain admission suppresses replay only when the waiter already owned the primary result before that drain began.

**Tech Stack:** Kotlin, coroutines, JUnit 5, Gradle, existing `TokenRefreshCoordinator` test hooks.

## Global Constraints

- No public API or new auth state-machine state.
- No change to reentrant skipped-flight failure ownership.
- No timing-based regression tests; use existing lifecycle barriers.
- Follow strict RED -> GREEN -> focused/full verification.
- Modify only the Android nested module until its independent review passes.
- No GitHub, remote-CI, iOS, or deferred-finding changes.

---

### Task 1: Make observed fatal delivery single-owner

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`

**Interfaces:**
- Consumes: `TokenRefreshCoordinator.refresh`, `TokenRefreshCoordinator.closeAndDrain`, the existing lifecycle-cleanup test hook, and `TokenRefreshFlight.didObserveResult`.
- Produces: unchanged public interfaces with corrected failure ownership.

- [ ] **Step 1: Add deterministic lifecycle barriers to the two observed-fatal tests**

For both `fatal refresh error observed by waiter is not rethrown by later drain`
and `wrapped fatal discard error after loaded pre commit cancellation escapes`,
configure the existing pre-lifecycle-removal hook with two
`CompletableDeferred<Unit>` values. After `assertFailsWith` returns the exact
fatal, await the entered barrier, start `closeAndDrain()` asynchronously, release
cleanup, and assert close completes successfully.

- [ ] **Step 2: Verify RED against the old selector**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
ANDROID_HOME=/Users/leoqin/Library/Android/sdk \
./gradlew --no-daemon :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.fatal refresh error observed by waiter is not rethrown by later drain' \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.wrapped fatal discard error after loaded pre commit cancellation escapes' \
  --rerun-tasks --console=plain
```

Expected: at least one test deterministically fails because
`closeAndDrain()` rethrows the same fatal instance after the waiter observed it.

- [ ] **Step 3: Apply the minimal selector fix**

In `TokenRefreshFlight.cancelAndDrain`, snapshot `didObserveResult` together
with cancellation admission under the flight mutex and pass that value to
`rethrowDrainResultFailure`. In the selector, snapshot explicit `drainFailure`,
current `didObserveResult`, and `taskFailure` under the same mutex. Throw
explicit `drainFailure` first. Suppress the primary failure only when the result
was already observed at drain admission; otherwise preserve the pending drain's
existing ownership. Do not change `takeSkippedTaskFailureForClose`.

- [ ] **Step 4: Verify focused GREEN and ownership controls**

Run the two repaired tests plus controls that prove an unobserved fatal and an
explicit cleanup failure remain drain-visible. Expected: all selected tests
pass with zero skips.

- [ ] **Step 5: Run module governance and regression gates**

Run the exact required network task and the unfiltered `mavio-network:test` in
the repository's strict environment. Then run the full module ten times using
the isolated `HOME`/`GRADLE_USER_HOME` command recorded in
`.superpowers/sdd/diagnose-android-fatal-refresh-stress.md`. Expected: every run
passes and neither observed-fatal test appears in a failure XML.

- [ ] **Step 6: Commit the nested implementation**

```bash
git add \
  mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt \
  mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git commit -m "fix: deliver observed refresh fatal once"
```

- [ ] **Step 7: Independent nested review**

Dispatch a fresh reviewer for spec compliance and code quality. Resolve every
P1/P2 finding with another RED/GREEN cycle; record any accepted P3 separately.

- [ ] **Step 8: Integrate the nested commit in the Android parent**

Advance only the `mavio-network` gitlink in the parent and commit it explicitly.
Dispatch a fresh parent reviewer to verify pointer ownership, clean worktrees,
and unchanged sibling modules.

- [ ] **Step 9: Re-run the previously blocked upload Task 5 gate**

Repeat the upload focused, required, full network, app, source/DEX,
dependency-verification, and coordinator JVM gates. Report API-26 runtime as
unavailable unless an API-26 device becomes available; do not claim it passed.
