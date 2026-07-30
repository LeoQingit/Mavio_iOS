# iOS Progress Cross-Thread Reentrant Cancellation

Status: complete

## What to build

Linearize intermediate progress callback start with cancellation without making
cancellation wait for an admitted callback to complete.

## Acceptance criteria

- [x] Cancellation before callback admission suppresses the callback.
- [x] Cancellation after callback start returns without waiting for the callback to complete.
- [x] A started callback can synchronously wait for cross-thread cancellation to return.
- [x] Terminal arbitration and custom queue behavior are not broadened in this issue.
- [x] Callback execution remains outside the relay lock.
- [x] No public API, thread, or queue is added.

## Implementation

- Intermediate callback admission and cancellation remain mutually exclusive under the relay lock.
- The lock-protected admission is the callback-start linearization point. Once it wins,
  cancellation returns without waiting for the user closure to complete; if cancellation
  wins first, the closure is never invoked.
- Cancellation clears pending delivery under the lock and returns immediately when callback start already won.
- The obsolete `DispatchGroup` completion wait and per-relay TLS callback marker are removed.
- Terminal ownership and callback queue selection are unchanged.

## TDD evidence

- RED: `testAdmittedIntermediateCallbackCanWaitForCrossThreadCancellation` failed in 0.304 seconds because cross-thread `cancel()` could not return until the callback's bounded wait expired.
- GREEN: the focused regression passed, with cancellation returning while the callback was still executing.
- The pipeline-level blocked-callback test verifies the cancelled send completes before the admitted callback is released.
- Pre-admission suppression, intermediate reentrancy, and terminal ownership tests remain green.
- `NetworkPipelineTests`: 264 tests, 0 failures.

## Files

- `mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- `mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

## Blocked by

None.
