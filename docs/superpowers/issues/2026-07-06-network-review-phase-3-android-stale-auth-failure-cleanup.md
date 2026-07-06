Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Prevent a late Android auth failure cleanup from clearing a newer app session committed after the failing request observed its token.

## Acceptance criteria

- [x] A focused app-networking test proves stale failure cleanup does not clear a newer token.
- [x] Fresh failure cleanup still clears the current token and user session.
- [x] Existing overlapping failure cleanup gate behavior remains intact.

## Completion notes

- Implemented in Android root commits `df73aaa`, `718d69b`, and `354b2cf`.
- Added generation-checked session clearing through `clearSessionIfSessionGeneration`.
- Follow-up review found overlapping cleanups could recapture a newer generation; fixed by storing the cleanup generation on the shared pending gate and completing the gate with whether a session was actually cleared.
- Follow-up review found cancellation could release the cleanup gate before cleanup completed; fixed by draining failure cleanup in `NonCancellable`.
- Verified with focused `AppAuthSessionCoordinatorTest` and `MavioAPIClientTest` Gradle runs under strict dependency verification.

## Blocked by

None - can start immediately.
