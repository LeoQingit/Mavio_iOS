# Session Invalidation Upgrade

Status: closed

## What to build

Allow a managed network session that has started graceful invalidation to later upgrade to force cancellation. This prevents logout, environment switching, or memory-pressure cleanup from leaving long-running requests alive after a previous graceful finish call.

## Acceptance criteria

- [x] Calling graceful finish then force cancel invokes the underlying cancel path.
- [x] Repeated force cancel calls remain idempotent.
- [x] Deinitialization still force-cancels a session that has only entered graceful finishing.
- [x] Existing network package tests pass.

## Resolution

Closed as already satisfied by committed `ManagedURLSession` implementation and tests.

Evidence:

- `ManagedURLSession.finishTasksAndInvalidate()` transitions from active to finishing, while `invalidateAndCancelIfNeeded()` still upgrades any non-cancelled state to `invalidateAndCancel()`.
- `testManagedURLSessionInvalidateAndCancelUpgradesAfterFinishTasksAndInvalidate` covers graceful finish followed by force cancel.
- `testManagedURLSessionRepeatedFinishAndCancelInvalidatesEachWayOnce` covers idempotent repeated force cancel.
- `testManagedURLSessionDeinitCancelsAfterOnlyFinishTasksAndInvalidate` covers deinit after graceful finishing.
- `testManagedURLSessionSerializesUnderlyingFinishBeforeCancel` covers concurrent finish/cancel ordering.

Verified on 2026-06-29:

```bash
swift test --package-path Packages/MavioNetwork
```

Result: 386 tests, 0 failures.

## Blocked by

None - can start immediately.
