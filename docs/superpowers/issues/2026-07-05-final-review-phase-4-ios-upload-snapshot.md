# Final Review Phase 4: iOS Replay-Safe Upload File Snapshot

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Align iOS replay-safe upload-file behavior with Android by replaying an immutable file snapshot rather than re-reading the caller's mutable original URL.

## Acceptance criteria

- [x] Replay-safe upload-file retries use one temporary snapshot across all attempts.
- [x] Mutating the original upload file between attempts does not change replay bytes.
- [x] Temporary snapshot files are cleaned up after success, failure, and cancellation paths.
- [x] Non-replayable upload-file requests preserve existing behavior.

## Completion notes

- iOS network package commit `db68cb6` creates one temporary snapshot for replay-safe upload-file endpoints and reuses it across transport and 401 replay attempts.
- Added regression coverage for mutating the original file between attempts.
- Related focused tests and the full `swift test --package-path Packages/MavioNetwork` suite passed: 440 tests, 0 failures.

## Blocked by

None.
