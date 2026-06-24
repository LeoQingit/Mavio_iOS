# Session Invalidation Upgrade

Status: ready-for-agent

## What to build

Allow a managed network session that has started graceful invalidation to later upgrade to force cancellation. This prevents logout, environment switching, or memory-pressure cleanup from leaving long-running requests alive after a previous graceful finish call.

## Acceptance criteria

- [ ] Calling graceful finish then force cancel invokes the underlying cancel path.
- [ ] Repeated force cancel calls remain idempotent.
- [ ] Deinitialization still force-cancels a session that has only entered graceful finishing.
- [ ] Existing network package tests pass.

## Blocked by

None - can start immediately.
