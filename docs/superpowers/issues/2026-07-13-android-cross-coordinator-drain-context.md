# Bind Android reentrant drain context to its coordinator

Status: complete
Priority: P2

## What to build

Prevent a refresh flight belonging to coordinator A from making `closeAndDrain` on coordinator B return before B's pending commit, discard, and close result complete.

## Acceptance criteria

- [x] Foreign flight context waits for the target coordinator's `closeCompletion`.
- [x] Same-coordinator reentrant close still avoids self-deadlock.
- [x] Pending cleanup failure from the target coordinator is delivered to the foreign caller.
- [x] No public API changes.
- [x] Focused and full Android network tests pass.

## Blocked by

None functionally; execute after `2026-07-13-android-refresh-waiter-cancellation-cleanup.md` to avoid overlapping edits.

## Resolution

Every current-flight context now carries its coordinator's private opaque identity. Only the owning coordinator may take the incomplete-close reentrant return; foreign callers await and observe the target completion. New regressions passed 2/2 and required tests passed 41/41. Final review also reproduced and corrected two test-only reentrant-drain timing defects: focused stress passed 20/20 and 30/30, the 74-test coordinator class passed three consecutive runs, and the full 644-test network gate finished with one optional skip and zero failures. Independent specification and quality reviewers approved the production change and both test corrections.
