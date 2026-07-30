# Clean Android Upload Snapshot Resources Before Guard Publication

Status: complete

## What to build

Give replay snapshot budget reservations and temporary directories deterministic cleanup ownership from acquisition through guard publication, including JVM fatal paths.

## Acceptance criteria

- [x] A JVM `Error` after budget reservation and before guard publication is rethrown unchanged.
- [x] The reservation is released and the partial snapshot directory is removed.
- [x] A subsequent same-size capture can reserve the full configured budget.
- [x] Existing success, cancellation, mutation, and stale-cleanup behavior remains unchanged.

## Resolution

`UploadFileReplayGuard.capture` now owns the replay budget reservation and temporary directory across every `Throwable` until guard publication. Nonfatal cleanup failures are suppressed on the selected primary, while a JVM fatal keeps or assumes primary identity.

The regression throws the same custom `Error` from the existing hook during the source file's second fingerprint after the snapshot copy. It verifies fatal identity, directory removal, and full same-size budget reuse.

## Verification

- RED: the new focused test failed with `snapshotRemains=true, budgetReuseFailure=InvalidRequest(reason=upload replay snapshot budget exceeded)`.
- GREEN: the new focused test passed.
- Focused snapshot controls passed together: 8 tests covering fatal cleanup, cancellation, mutation, budget rejection, and stale-directory cleanup.
- `git diff --check` passed for the two owned Kotlin files.

## Review follow-up

- [x] Treat a `deleteRecursively()` result of `false` as cleanup failure and suppress it on the primary fatal.
- [x] Retain the exact created snapshot directory in the regression and assert that exact path no longer exists.
- [x] Construct the replay-budget reservation owner before incrementing `inFlightBytes`.
- [x] Cover reservation-initialization `Error` with a deterministic internal test hook and prove full budget reuse.
- [x] Run the expanded 10-test snapshot control set freshly with `--rerun-tasks`.

Review-fix verification: `NetworkPipelineTest` reported `tests="10" skipped="0" failures="0" errors="0"`; all eight Gradle tasks executed. The owned Kotlin diff also passed `git diff --check`.

## Final-review fatal precedence follow-up

- [x] A cleanup JVM `Error` dominates a primary snapshot cancellation by exact identity through public `NetworkClient.send`.
- [x] The original `CancellationException` remains attached to the fatal as suppressed context.
- [x] Reservation release and partial-directory deletion are attempted independently; the regression proves full budget reuse and exact-directory removal.
- [x] Plain cancellation and primary-fatal/nonfatal-cleanup behavior remain unchanged.

The cleanup arbiter now carries the selected primary through both reservation and directory cleanup. A newly observed cleanup fatal replaces a nonfatal primary and suppresses that prior failure; later cleanup still runs and is folded into the selected fatal.

Final-review verification:

- RED: the focused public-send regression failed because `CancellationException("cancelled during second upload fingerprint")` escaped instead of `PipelineFatalTestError`.
- GREEN: the same regression passed with exact fatal identity, cancellation suppression, exact-directory removal, full budget reuse, and no transport attempt.
- Focused snapshot suite: `NetworkPipelineTest` reported `tests="21" skipped="0" failures="0" errors="0"`; all eight Gradle tasks executed with `--rerun-tasks`.
- Independent re-review approved fatal identity, single cancellation context,
  independent cleanup attempts, idempotent reservation close, exact-directory
  removal, budget reuse, and internal-only test hooks.
- Final fresh Android module gate executed 597 tests with one existing skip and
  zero failures; required tests, JaCoCo verification, and critical coverage
  targets passed.

## Blocked by

None - can start immediately.
