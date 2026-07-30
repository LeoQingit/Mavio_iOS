# iOS Managed Session Collector Atomic Publication

Status: complete
Type: AFK

## What to build

Make delegate-backed iOS data and upload request setup linearizable with managed-session invalidation. A terminal callback that arrives during setup must be retained and delivered exactly once, and an admitted URLSession task must be visible to the delegate router before session invalidation can begin.

## Acceptance criteria

- [x] A terminal result arriving before continuation publication is delivered promptly and exactly once.
- [x] Managed data-task and upload-task admission atomically creates and registers the suspended task with respect to session invalidation.
- [x] Invalidation before admission rejects task creation; invalidation after admission produces cancellation without hanging.
- [x] Caller cancellation, delegate completion, registration failure, and body-limit termination share one terminal arbitration path.
- [x] Terminal cleanup leaves no stale router mapping or retained collector/task graph.
- [x] Existing public API and data/upload runtime semantics remain unchanged.
- [x] Focused tests, the full MavioNetwork test suite, and Thread Sanitizer where supported pass.

## Blocked by

None - can start immediately.

## 2026-07-13 follow-up

Cancellation after collector publication but before `URLSessionTask.resume()` can still start the request. Add a deterministic regression and linearize the final start permission with cancellation while preserving exactly-once completion and cleanup.

- [x] Cancellation that wins after collector publication prevents `resume()`.
- [x] Cancellation result, task cancellation, and unregister remain exactly once.
- [x] Existing public API remains unchanged.

### TDD evidence

- Compile RED: `swift test --filter ManagedSessionCollectorPublicationTests.testCallerCancellationAfterPublicationPreventsTaskStart` exited 1 because `onTaskPublishedForTesting` did not exist.
- Behavioral RED after adding only the deterministic publication hook: the same command exited 1; 1 test ran and failed because `resumeCount` was `1`, expected `0`.
- GREEN: the same command exited 0; 1 test ran with 0 failures.
- Focused regressions: `swift test --filter 'ManagedSessionCollectorPublicationTests|NetworkErrorBackendTests|NetworkPipelineTests.testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress'` exited 0; 47 tests ran with 0 failures.

## Design

See `docs/superpowers/specs/2026-07-11-ios-managed-session-collector-publication-design.md`.
