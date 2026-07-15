# Android Raw-Progress Fatal Timing Determinism Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development`.

**Goal:** Remove a false-negative scheduling race from one Android transport
test while preserving the production non-blocking cleanup contract.

**Architecture:** The progress observer owns one latch while the interceptor
owns another. The observer first announces that it is running, then blocks. The
interceptor may throw only after that announcement and explicit release from the
test thread. This establishes the precondition without sleeps or production
hooks.

**Tech Stack:** Kotlin/JVM, coroutines-test, OkHttp, JUnit, Java concurrency
primitives, Gradle, JDK 17.

## Global constraints

- Modify only `OkHttpTransportTest.kt` in the committed nested-module change.
- The temporary production mutation must be restored byte-for-byte and never
  committed.
- Preserve exact fatal identity, exactly-once uncaught delivery, and transport
  completion before observer release.
- Keep watchdogs bounded and release every latch in `finally`.
- Do not add sleeps, retries, production hooks, or longer timeouts as the fix.

### Task 1: Establish the deterministic fixture and mutation proof

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Temporarily mutate and restore:
  `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`

- [ ] Record baseline focused GREEN and retain the historical full-coverage
  failure as the original race evidence.
- [ ] Add `transportFailureMayProceed`. After writing the body, the interceptor
  must wait for `callbackEntered` with a CI-tolerant watchdog, then wait for the
  explicit transport-failure release before throwing `IOException`.
- [ ] In the assertion thread, wait for `callbackEntered`, release
  `transportFailureMayProceed`, require transport completion while
  `releaseCallback` is still closed, then release the callback and require the
  exact fatal once.
- [ ] Count down both `transportFailureMayProceed` and `releaseCallback` in
  `finally` so any failed assertion cannot strand an OkHttp worker.
- [ ] Temporarily replace only the failure-path
  `uploadProgressBody.get()?.discard()` with `cancel()`. Require the focused test
  to RED at the bounded transport-completion assertion, restore the source
  exactly, and rerun GREEN. Do not commit the mutation.

### Task 2: Verify, review, and integrate

- [ ] Run the focused test at least 30 sequential times with JDK 17, no Gradle
  daemon, Kotlin in-process, and adequate heap/metaspace.
- [ ] Run `successful response reports late raw progress fatal exactly once`,
  the full `OkHttpTransportTest`, nested `test --rerun-tasks`,
  `requiredNetworkTests`, and `check`.
- [ ] Verify `git diff --check`, a clean production-source diff, and exact
  test-only nested commit scope; commit the nested module.
- [ ] Generate a nested review package and require independent runtime/test
  reviewers to return `0 Critical / 0 Important / 0 Minor`.
- [ ] Advance the Android parent gitlink to the reviewed nested commit and
  commit only that gitlink.
- [ ] Update the issue, this plan, the final integration plan, and the task
  report with RED/GREEN counts, commit SHAs, review results, and clean status.
