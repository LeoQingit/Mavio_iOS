# Android Progress Ownership And Required-Gate Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development`. Execute one task at a time and stop for
> independent review after each implementation task.

**Goal:** Preserve first-failure ownership between asynchronous upload progress
and downstream response handling, prevent progress-owned cancellation from
starting auth/retry side effects, and make the Android required gate an exact
mirror of its registered runtime sentinels.

**Architecture:** Linearize progress recording and ordinary-failure selection
under the existing `UploadProgressMailbox` lock. Keep the public and transport
layers unchanged; expose only narrow wrappers through `MonotonicUploadProgress`
and choreograph fences in `EndpointPipeline`. Treat required-test governance as
a separate TDD slice.

**Tech Stack:** Kotlin/JVM 17, kotlinx-coroutines 1.9.0, OkHttp 4.12,
MockWebServer, kotlin.test, Gradle.

## Global Constraints

- No public API changes.
- No blocking post-transport drain and no serialization of progress before
  decode.
- Never invoke callbacks, handlers, continuation resumes, uncaught reporting,
  or throws while holding the mailbox lock.
- Keep JVM-fatal, caller cancellation, request-epoch, auth invalidation, retry
  budget, and response-body ownership semantics unchanged.
- Do not modify `OkHttpNetworkTransport.kt`.
- Do not touch any binding exclusion.

---

### Task 1: TDD logical-send progress ownership

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify only if the outer safety net is demonstrably required by RED evidence: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] Add these exact deterministic tests before production changes:
  - `progress cancellation recorded before blocked decoder failure owns send`
  - `progress fatal recorded before blocked decoder failure owns send exactly once`
  - retain `decoder failure preserves request error and reports later upload progress fatal once`
  - `progress cancellation after upload 401 prevents refresh commit and replay`
- [x] Run the four-test filter and record RED: the first, second, and fourth new
  tests must fail for the confirmed ownership defects while the inverse-order
  control remains green.
- [x] Add an internal mailbox owner state with `TransportAttempt`, `Open`,
  `Progress`, `Ordinary`, and `Finished` states. Record progress failure and its
  owner transition in the existing callback-failure critical section.
- [x] Add non-suspending mailbox operations to hand off after transport,
  atomically select ordinary ownership with the late-fatal fallback, and fence
  post-transport side effects. Inspect raw retained failure even while handler
  delivery is pending.
- [x] Add narrow `MonotonicUploadProgress` wrappers. Invoke returned handlers or
  throw returned failures only after unlocking.
- [x] In `EndpointPipeline`, hand off immediately after transport success. Add
  an internal default-no-op `afterTransportSuccessHandoff(statusCode)` test hook.
- [x] Fence retry sleep/recursion, force refresh, failure reporting, refresh
  return, and auth replay. Select ordinary ownership before any suspending
  terminal cleanup and in decoder/body-limit/auth terminal paths.
- [x] Keep the existing fatal and ambient-cancellation checks before ordinary
  arbitration. Keep retries open while retry remains allowed; claim `Ordinary`
  only when the path becomes terminal.
- [x] Run the four ownership tests plus existing retry-gap, terminal-progress,
  ordinary-drain, and late-fatal controls. Record GREEN.
- [x] Run `git diff --check`, commit the nested Android change, and report the
  base/head SHAs and exact test counts.

### Task 2: Independent runtime review

- [x] Dispatch a fresh reviewer with the Task 1 base/head diff and the design.
- [x] Require explicit review of lock reentrancy, pending-handler handoff,
  exactly-once fatal reporting, recursive retry lifetime, 401 side-effect
  fencing, and inverse-order behavior.
- [x] Return every Critical/Important finding to the Task 1 implementer for a
  new RED regression and fix.
- [x] Repeat review until no unresolved P1/P2 finding remains.

### Task 3: TDD exact required-test governance

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

- [x] Add mutation-oriented RED tests proving the smoke guard fails when a
  required identity is omitted, extra, renamed, or duplicated.
- [x] Register the three confirmed broad-only runtime tests in
  `requiredNetworkTests`.
- [x] Register the strongest new progress ownership regressions from Task 1.
- [x] Replace the 19-name partial smoke list with an independent complete
  literal set and exact set comparison against all identities parsed from the
  `requiredNetworkTests` map.
- [x] Assert class ownership as well as display-name equality where necessary
  to prevent same-name substitution across test classes.
- [x] Run the smoke test in RED/GREEN and then
  `:mavio-network:requiredNetworkTests`.
- [ ] Run `git diff --check`, commit the nested change, then advance and commit
  the Android parent gitlink.

### Task 4: Independent governance review

- [x] Dispatch a fresh reviewer with the Task 3 base/head diff.
- [x] Require mutation probes for each of the three previously broad-only
  invariants and for omitted/extra/duplicate required identities.
- [x] Resolve all P1/P2 findings through TDD and repeat review until clean.

### Task 5: Integration verification and closure

- [x] Run focused Android ownership tests with `--rerun-tasks`.
- [x] Run `:mavio-network:requiredNetworkTests :mavio-network:check`.
- [x] Run the Android parent required tests, full tests, and release assembly.
- [x] Run relevant iOS package/app gates to prove no cross-repository contract
  or gitlink regression; do not reinterpret excluded CI/download failures.
- [ ] Re-dispatch Android transport and governance reviewers against the final
  heads.
- [ ] Close both new issues and all completed 2026-07-14 remediation issues with
  command/test evidence.
- [ ] Commit issue closure and parent gitlink updates. Verify clean status and
  `git diff --check` in all four repositories.
