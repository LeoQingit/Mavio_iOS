# Return Android terminal progress fatal through the send owner

Status: complete

## What to build

Retire attempt-scoped progress failure ownership after transport success so a terminal callback fatal is delivered to the logical send still awaiting terminal completion, not the process uncaught handler.

## Acceptance criteria

- [x] Terminal fatal reaches the awaiting caller exactly once.
- [x] No uncaught report occurs while the caller can still receive the fatal.
- [x] Fatal after caller cancellation remains reported exactly once through the uncaught path.
- [x] Committed success remains unaffected by ordinary observer exceptions and terminal cancellation policy.
- [x] Raw progress failures arriving after transport ownership retires have an exact-once fallback owner.
- [x] Transport failure and caller cancellation do not synchronously wait for a blocked raw observer.

## Evidence

- Reopened after an independent 2026-07-12 review reproduced an uncovered ownership gap: when caller cancellation wins while the terminal callback is still blocked, attempt ownership has already retired and the logical mailbox can retain a later fatal without propagating or reporting it. Completion now requires a public regression that cancels `send`, releases terminal delivery to throw, and observes caller cancellation plus exactly one uncaught report.
- Follow-up RED: restoring the old blocking terminal quiescence made the strengthened
  public `NetworkClient.send` regression fail because caller cancellation could not
  complete before the terminal callback was released.
- Follow-up GREEN: caller cancellation now completes first with `CancellationException`;
  after the blocked terminal callback is released, its fatal reaches the uncaught
  handler exactly once. The focused regression and the five-test follow-up bundle pass.

- After a successful attempt is published, `OkHttpNetworkTransport` settles the success owner and unregisters its attempt-scoped progress failure handler. A terminal fatal therefore remains in the existing logical mailbox instead of being consumed or reported by transport.
- `MonotonicUploadProgress` waits for terminal delivery. It throws the retained fatal to an active logical send exactly once; if caller cancellation has already won, it reports that fatal through the uncaught handler exactly once and then preserves caller cancellation.
- The cancelled-caller production path now keeps a logical terminal-delivery owner after transport success: cancellation remains the caller-visible result, while a fatal released by the blocked `1.0` callback is handed to the existing uncaught policy exactly once. The active-caller path still returns the same fatal exactly once with no uncaught report.
- RED: removing the logical terminal-fatal handoff made the public `NetworkClient.send` test return success instead of the fatal.
- GREEN: the focused pipeline/transport run passed active-caller fatal delivery, cancelled-caller uncaught fallback, transport completion ownership, nonblocking callback, and shared-worker tests.
- Publication `tryResume` RED: with the success owner claimed and the publication hook throwing immediately before `tryResume`, the old implementation timed out after one real second because `SuccessPendingPublication` was never settled and the continuation was never completed. GREEN returns `NetworkError.RequestFailed` with the original failure as its cause.
- Publication unregister RED: the new public transport regression initially failed to compile because no unregister fault injection point existed. GREEN moves successful-call unregister before continuation reservation; an injected unregister failure is therefore settled and delivered once as `NetworkError.RequestFailed`, while the failure publisher completes the continuation in `finally` even if cleanup fails.
- Publication `completeResume` RED: a real one-shot rejecting `CoroutineDispatcher`, armed after continuation reservation, made `completeResume` throw and left the Gradle test process hung until it was terminated with exit 130. GREEN retries the already-reserved token once; the same test completes in under one second with HTTP 200, and the outer suspend outcome still decides Success versus prompt cancellation.
- Publication adjacency run passed 6/6: the three throwing points, fatal waiting on publication plus caller cancellation, prompt cancellation after reservation, and the socket-failure/progress-cancellation race.
- Full `OkHttpTransportTest` passed 84 tests with 0 failures, 0 errors, and 0 skipped. The combined `NetworkPipelineTest` + `OkHttpTransportTest` run passed 197 + 84 tests with no failures, errors, or skips; all focused and full runs used `--rerun-tasks`. The scoped `git diff --check` passed.
- Full module verification passed: `./gradlew test --rerun` and `./gradlew check` (including required tests, JaCoCo verification, and critical coverage targets).
- Independent full-layout verification passed `:mavio-network:test` with 559 tests, 0 failures, 0 errors, and 1 skipped; `:mavio-network:check` and `:mavio-network:jacocoTestReport` also passed.
- Diff hygiene passed for the Android module and both requested issue records.
- Final independent read-only review passed the publication and logical-fallback ownership paths, including exactly-once reporting, prompt cancellation, bounded worker usage, reference release, and nonblocking transport behavior.
- Ordinary observer exceptions and terminal observer cancellation still leave committed success unchanged. No public API or additional state machine was introduced.
- Raw progress callbacks have no managed pipeline owner. Once HTTP success is committed, the request-body mailbox hands a still-running raw observer to a lightweight fallback: a late `Error` is reported and consumed exactly once, while a late `CancellationException` preserves HTTP success.
- Raw-success RED: a real OkHttp request returned HTTP 200, then the released callback threw a wrapped fatal, but no uncaught report arrived. GREEN preserves HTTP 200 and reports the same fatal exactly once.
- Raw-transport-failure RED: transport completion remained blocked behind a raw observer. GREEN atomically transfers ownership without waiting: a failure that wins before the handoff remains caller-owned; a later fatal is reported exactly once; a later cancellation is consumed silently. Existing observer-fatal-versus-transport-error tests remain the control for the pre-handoff case.
- Final isolated verification used one non-daemon, in-process Kotlin compiler build after cleaning generated outputs: both new tracer tests passed independently, then the full `OkHttpTransportTest` suite passed 86 tests with 0 failures, 0 errors, and 0 skipped. Scoped Android and central-issue `git diff --check` passed.

## Files

- `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- `mavio_ios/docs/superpowers/issues/2026-07-12-android-terminal-progress-fatal-owner.md`

## Blocked by

- `2026-07-12-android-progress-cancellation-before-retry.md`

## Dispatcher contract decision

Option A accepted: a custom `CoroutineDispatcher` that permanently rejects every
continuation resume violates the caller contract. The transport preserves normal
dispatch and bounded transient-rejection recovery, but will not depend on unsupported
kotlinx.coroutines internals to bypass a permanently rejecting dispatcher.

Final stable-worktree verification ran `./gradlew --no-daemon test --rerun-tasks
check`: 32 suites / 568 tests, 0 failures, 0 errors, 1 existing skip; required tests,
JaCoCo verification, and critical coverage passed.
