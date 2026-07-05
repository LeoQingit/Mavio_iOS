# Final Review Phase 4: iOS Replay-Safe Upload File Snapshot

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Align iOS replay-safe upload-file behavior with Android by replaying an immutable file snapshot rather than re-reading the caller's mutable original URL.

## Acceptance criteria

- [ ] Replay-safe upload-file retries use one temporary snapshot across all attempts.
- [ ] Mutating the original upload file between attempts does not change replay bytes.
- [ ] Temporary snapshot files are cleaned up after success, failure, and cancellation paths.
- [ ] Non-replayable upload-file requests preserve existing behavior.

## Blocked by

None.
