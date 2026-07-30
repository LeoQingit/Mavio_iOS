# Android Owned Transport Close Stack Overflow Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use
> `superpowers:subagent-driven-development` and
> `superpowers:test-driven-development`.

**Goal:** Prevent owned OkHttp teardown from recursively rejecting a deep
canceled ready queue while preserving non-blocking close and resource ownership.

**Architecture:** The transport closes admission first, then arms a one-shot
Dispatcher-idle cleanup before canceling active calls. Canceled ready calls are
allowed to pass through the live executor in OkHttp's normal asynchronous
promotion batches. The cleanup restores any prior idle callback and shuts the
owned executor exactly once after ready and running counts both reach zero. An
explicit post-cancel idle check covers the already-idle case without racing the
last running completion.

**Tech Stack:** Kotlin/JVM, coroutines/JUnit, OkHttp 4.12 Dispatcher, existing
`OkHttpNetworkTransport` ownership model and required-test registry.

## Global constraints

- Test the real owned `close()` behavior using an internal injected-client seam.
- Do not block `close()` waiting for network callbacks.
- Do not shut down an injected/borrowed client's executor.
- Do not replace OkHttp Dispatcher or mutate its private ready queue.
- Keep the implementation minimal and local to transport ownership cleanup.

### Task 1: Establish a deterministic deep-queue RED

- [x] Add an internal owned-test factory without widening public API.
- [x] Use a controlled executor and real Dispatcher with one admitted slot to
  build a deep ready queue behind a held first call.
- [x] Prove the old shutdown order recursively rejects promotions; bound and
  clean the probe so no executor, request, or coroutine survives the test.

### Task 2: Defer owned executor shutdown until Dispatcher idle

- [x] Arm one one-shot idle callback before active-call cancellation and compose
  rather than silently discard a prior callback.
- [x] Cancel transport calls and Dispatcher calls using the existing paths.
- [x] After cancellation, atomically check both queued and running counts and
  trigger cleanup immediately when already idle.
- [x] Preserve immediate connection-pool eviction/cache close and borrowed
  client behavior unless the RED proves a lifecycle conflict.

### Task 3: Lock lifecycle behavior and governance

- [x] Assert deep close has bounded stack, all request completions settle once,
  Dispatcher reaches zero, and owned executor eventually shuts down.
- [x] Retain/extend empty-close, active-close, idempotent-close, and borrowed
  executor ownership tests.
- [x] Register one exact regression identity in the authoritative required-test
  set and all validators that mirror it.

### Task 4: Verify, review, and integrate

- [x] Run focused RED/GREEN tests, `OkHttpTransportTest`, required runtime gate,
  full `:mavio-network:check`, and release/source gates that cover this module.
- [x] Run independent production-runtime, test-quality, and governance reviews;
  resolve every confirmed finding.
- [x] Commit the nested Android module, advance the Android parent gitlink, then
  close this issue/plan with exact evidence and commit IDs.

## Completion evidence

- RED probes reached real `StackOverflowError` at deep queue sizes. The durable
  regression was then reduced to 64 calls and a direct pre-shutdown invariant,
  eliminating stack-size dependence and O(n^2) test allocation.
- GREEN: focused regression, 103 transport tests, 78 required tests, and full
  `check` with 691 tests all passed; there were no failures/errors and one
  pre-existing skip.
- Reviews first found an overlarge recovery fixture and unbounded waits. After
  replacing it with a standard `ThreadPoolExecutor`, rejection counter, idle
  latch, and bounded coroutine cleanup, all review tracks returned 0 findings.
- Commits: Android module `d9098f6`; Android parent `7dcc4fb`.
