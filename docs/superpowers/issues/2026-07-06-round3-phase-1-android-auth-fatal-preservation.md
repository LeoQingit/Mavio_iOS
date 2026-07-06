## What to build

Preserve fatal Android token-refresh task errors that occur after the final waiter cancels, so `closeAndDrain()` cannot silently lose JVM-fatal failures.

## Acceptance criteria

- [ ] A test reproduces last-waiter cancellation followed by fatal refresh task failure.
- [ ] The cancelled waiter still receives cancellation.
- [ ] `TokenRefreshCoordinator.closeAndDrain()` rethrows the fatal error.
- [ ] Existing coordinator cancellation and close tests pass.

## Blocked by

None - can start immediately.

