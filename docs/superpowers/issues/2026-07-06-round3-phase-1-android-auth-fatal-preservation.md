Status: complete
Label: complete

## What to build

Preserve fatal Android token-refresh task errors that occur after the final waiter cancels, so `closeAndDrain()` cannot silently lose JVM-fatal failures.

## Acceptance criteria

- [x] A test reproduces last-waiter cancellation followed by fatal refresh task failure.
- [x] The cancelled waiter still receives cancellation.
- [x] `TokenRefreshCoordinator.closeAndDrain()` rethrows the fatal error.
- [x] Existing coordinator cancellation and close tests pass.

## Completion notes

- Added `fatal refresh error after last waiter cancellation is rethrown by drain`.
- Added `fatal refresh error observed by waiter is not rethrown by later drain`.
- Added `reentrant close and drain during commit does not complete global close before commit finishes`.
- Added `reentrant close and drain during discard does not self join current flight`.
- Added coordinator-level storage for unobserved fatal refresh failures after a flight has already left the active map.
- Replaced thread-local reentrant detection with a coroutine-context flight marker.
- Records unobserved fatal failures from cancellation handling under `NonCancellable`.
- Added a test-only flight-completion hook so the fatal-after-cancellation regression drains after flight completion, proving the stored-fatal path.
- Verified focused regression tests, `./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'`, and `./gradlew :mavio-network:test`.

## Blocked by

None - can start immediately.
