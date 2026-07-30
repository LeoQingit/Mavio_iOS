# Preserve Android progress cancellation across retry attempts

Status: complete

## What to build

Keep a late progress cancellation or fatal visible to the logical request after one transport attempt returns a retryable response and before another POST or upload attempt starts.

## Acceptance criteria

- [x] A progress cancellation arriving during retry sleep prevents the next attempt.
- [x] A fatal remains owned exactly once and is not consumed by a completed attempt.
- [x] Terminal observer failures after the committed logical success retain the separate accepted policy.
- [x] Replay-safe behavior is unchanged when no observer failure occurs.

## Evidence

- RED: in a source snapshot with the completed-attempt unregister and retry-boundary mailbox checkpoint removed, the real OkHttp + MockWebServer replay-safe upload failed `expected: <1> but was: <2>` after the first 503 while its blocked progress callback raised `CancellationException` during retry sleep.
- GREEN: completed attempts unregister their attempt-scoped failure handler; late cancellation/fatal remains in the logical mailbox and is checked before every subsequent transport attempt and before logical success commit.
- The cancellation and fatal regressions each leave `MockWebServer.requestCount == 1`; the fatal is returned to the caller exactly once and is not reported uncaught.
- Success publication has an explicit pending owner; cancellation racing that publication keeps a late fatal on the established uncaught fallback exactly once.
- Non-terminal cancellation remains pre-commit and cancellation-winning; terminal observer cancellation remains post-commit and cannot reverse success.
- Existing no-failure replay-safe upload still retries 503 and preserves the payload across both attempts.
- Prompt-cancellation RED: after cancelling during the 503 retry gap, the quiescing implementation kept `request.await()` pending while the user callback remained blocked.
- Prompt-cancellation GREEN: logical cancellation atomically installs a fatal-only fallback owner and performs a non-waiting discard. `request.await()` returns `CancellationException` before the callback is released; the later wrapped fatal is reported uncaught exactly once and `MockWebServer.requestCount` remains 1. If no callback/failure delivery is active, discard clears the fallback reference synchronously.
- Focused GREEN: late cancellation, late fatal ownership, and no-failure replay-safe 503 upload tests passed together.
- Final source-identical isolated regression: `NetworkPipelineTest` 197 tests plus `OkHttpTransportTest` 84 tests, 0 skipped/failures/errors, `BUILD SUCCESSFUL` (281 total).
- Source-identical isolated module gate: 559 tests completed, 1 skipped, 0 failures/errors, `BUILD SUCCESSFUL`.
- `git diff --check`: passed.

## Blocked by

None.

## Reopened follow-up

- Logical progress quiescence must be cancellation-aware; a blocked observer cannot
  delay request/session-epoch cancellation.
- Logical cancellation must replace attempt-scoped failure ownership immediately with
  the lightweight late-fatal fallback.

## Reopened follow-up evidence

- RED: after the real OkHttp interceptor reached a socket failure and the logical owner
  had waited 250 ms in progress quiescence, cancelling the request still failed to
  complete within one second while the observer remained blocked.
- GREEN: `ManagedUploadProgressCallback.awaitQuiescence` is now suspend and delegates to
  the mailbox's cancellation-aware wait. The same public request completes with
  `CancellationException` before the observer is released.
- Logical cancellation atomically clears the attempt-scoped failure handler and retains
  only a lightweight late-fatal reporter. A deterministic mailbox test observes
  `(attempt=false, fallback=true)` during the blocked callback and
  `(attempt=false, fallback=false)` after a no-fatal return.
- Focused follow-up bundle passed all five cancellation, terminal-fatal, ownership,
  saturation, and accepted-work barrier regressions.
- Fresh broad `NetworkPipelineTest` and module `check` remain assigned to the main
  thread for serial execution after the concurrent OkHttp worker completes.
- Final stable-worktree serial gate: `./gradlew --no-daemon test --rerun-tasks check`
  executed 32 suites / 568 tests with 0 failures, 0 errors, and 1 existing skip;
  required tests, JaCoCo verification, and critical coverage all passed.
