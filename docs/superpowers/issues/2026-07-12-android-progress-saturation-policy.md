# Decide Android progress behavior under executor saturation

Status: complete

Decision: Hybrid terminal fallback. Intermediate progress is best-effort under global executor saturation. A successful request delivers terminal `1.0` exactly once when normal delivery or bounded fallback admission succeeds; terminal progress is best-effort only when both fallback workers and all eight queue slots are occupied.

## What to build

Choose and enforce one observable contract when all bounded progress workers are blocked: terminal delivery, fail-open availability, or a hybrid terminal fallback.

## Acceptance criteria

- [x] The selected behavior is explicit and tested under deterministic saturation.
- [x] Transport threads remain isolated from user callbacks.
- [x] Resource usage remains bounded.
- [x] Shared progress documentation and parity expectations match the decision.

## Evidence

- The normal intermediate lane remains bounded at two shared workers with a zero-capacity `SynchronousQueue`.
- Intermediate values remain best effort. When dispatch is rejected before this observer has ever started, pending intermediate values are discarded but the observer is retained for one terminal fallback after logical success.
- The logical send submits fallback terminal `1.0` to a dedicated non-transport executor with exactly two daemon workers, an eight-task `ArrayBlockingQueue`, and `AbortPolicy`. Accepted callbacks are awaited; rejected admission invokes no user code, releases the observer reference, stores no overflow work, and preserves the successful business response.
- A real same-host OkHttp regression proves five successful `Dispatchers.Unconfined` uploads can block accepted terminal callbacks without retaining OkHttp callback slots: a sixth request starts and completes before those callbacks are released.
- A bounded-overload regression occupies both fallback workers and all eight queue slots, then proves the eleventh terminal callback is dropped while its decoded response succeeds, active work remains two, and queued work remains eight.
- RED: with both progress workers deterministically blocked and the fallback removed, the third successful request returned with `expected: <[1.0]> but was: <[]>`; old behavior dropped terminal progress.
- Historical intermediate GREEN: `NonCancellable + Dispatchers.Default` restored terminal delivery, but was rejected because blocking observer work could escape the bounded executor. A later inline logical-owner fallback also delivered `[1.0]`, but the final transport review found that `Dispatchers.Unconfined` could run it inside OkHttp `onResponse`.
- Saturation regressions also prove cancellation and failed requests emit no terminal value, while a terminal fatal reaches `send` as the original fatal instance exactly once.
- Full-suite RED also exposed transient `SynchronousQueue` handoff rejection between ordinary requests. Dispatch now retries only while fewer than both workers are active; true two-worker saturation still rejects immediately, and the shared upload-progress fixture remains GREEN.
- Focused `NetworkPipelineTest`/`OkHttpTransportTest` coverage passed for saturation, nonblocking body writes, bounded shared workers, active-caller terminal fatal ownership, and cancelled-caller uncaught fallback.
- Full module verification passed: `./gradlew test --rerun` and `./gradlew check`. Shared `docs/android-network-contract.md` now records Android's best-effort intermediate progress and terminal fallback as an intentional platform-local executor policy.
- Independent verification passed the 4 focused ownership/saturation cases together, all 196 `NetworkPipelineTest` and 81 `OkHttpTransportTest` cases, then the full-layout `:mavio-network:test` with 559 tests, 0 failures, 0 errors, and 1 skipped. `:mavio-network:check` and `:mavio-network:jacocoTestReport` passed.
- Exact-intermediate tests use an internal executor-idle barrier to establish their unsaturated precondition without changing production fail-open scheduling.
- Final root-layout verification passed `:mavio-network:test`, `:mavio-network:check`, and `:mavio-network:jacocoTestReport` together: 559 tests executed with 0 failures, 0 errors, and 1 skipped.
- Diff hygiene passed for the Android module and both requested issue records.
- No public API or new progress state machine was added.
- No `TokenRefreshCoordinator` or iOS runtime source was changed for this issue.

## Files

- `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`
- `mavio_android/docs/android-network-contract.md`
- `mavio_ios/docs/superpowers/issues/2026-07-12-android-progress-saturation-policy.md`

## Blocked by

None - decision completed.

## First reopened follow-up (superseded)

- The first follow-up required terminal fallback on the logical request owner rather
  than an unbounded global dispatcher queue.
- It also required a deterministic accepted-work barrier rather than approximate
  executor counters.

## First reopened follow-up evidence (historical)

- RED: under deterministic two-worker saturation, the third terminal callback ran on
  `DefaultDispatcher-worker-*` instead of its named logical request owner.
- GREEN: terminal fallback now invokes synchronously on the logical owner after success
  commit. It creates no task/thread and dispatches to neither `Dispatchers.Default` nor
  the bounded progress executor; the focused regression observes
  `logical-progress-owner`.
- RED: the executor exposed no accepted-work contract and idle setup polled
  `ThreadPoolExecutor.taskCount/completedTaskCount`.
- GREEN: successful submission publishes an accepted counter under the same lock;
  worker `finally` publishes completion, and the test barrier waits for its captured
  accepted target. The deterministic test proves the barrier remains blocked while the
  accepted callback is blocked and returns after that exact work completes.
- Focused follow-up bundle passed 5/5, and the raw OkHttp compatibility slice passed
  3/3. Main-thread serial verification subsequently passed full `test --rerun-tasks`
  and `check`, including required tests, JaCoCo verification, and critical coverage.
- The final stable-worktree run executed 32 suites / 568 tests with 0 failures,
  0 errors, and 1 existing skip.
- Final-review RED found that historical delivery of `0.0` disabled the same fallback:
  later transient executor saturation returned success with only `[0.0]`. GREEN now
  keys fallback eligibility to the mailbox's current `running` state, so an idle
  mailbox delivers `[0.0, 1.0]` without adding workers or queues.
- Latest module gate passed 32 suites / 572 tests with 0 failures, 0 errors, and 1
  existing skip, including required tests, JaCoCo, and critical coverage checks.

## Final-review follow-up

- Inline logical-owner fallback is superseded because an unconfined continuation can
  resume inside OkHttp `onResponse` and retain a per-host callback slot while user code
  blocks.
- Terminal fallback therefore uses a private bounded non-transport executor with two
  daemon workers and eight queue slots. There is no caller-runs path, unbounded
  overflow, or per-request thread.
- Terminal `1.0` remains exact when normal delivery or bounded fallback admission
  succeeds. When both fallback workers and all eight queue slots are occupied, it is
  best-effort and the already-successful send remains successful.

## Final-review follow-up evidence

- Witnessed RED: five blocked unconfined terminal callbacks retained all five same-host
  OkHttp callback slots, so a sixth request did not reach MockWebServer.
- Witnessed RED: ten fallback callbacks ran on caller threads instead of two bounded
  workers (`expected: <2> but was: <10>`).
- GREEN: the two final-review regressions pass together, and the adjacent 36-test
  progress/terminal-fallback selection passes with direct internal hooks and
  deterministic latch/monitor barriers.
- Governance GREEN: all four `NetworkGradleSmokeTest` cases pass and
  `requiredNetworkTests` executes the exact 73/73 registered identities.
