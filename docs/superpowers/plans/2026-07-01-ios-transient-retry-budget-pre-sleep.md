# iOS Transient Retry Budget Pre-Sleep Implementation Plan

## Goal

Reject iOS transient transport retry delays that cannot fit within the remaining resource timeout before invoking the retry sleeper.

## Scope

- iOS package only.
- Production target: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift` and, if needed, internal retry helper shape.
- Tests: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`.

## Tasks

1. Add a failing test for over-budget transient retry.
   - Use a deterministic retry sleeper that records calls.
   - Configure the client with an effectively exhausted retry resource budget.
   - Assert the original transient request failure is thrown.
   - Assert the retry sleeper is not called and no second request is sent.

2. Implement the pre-sleep budget guard.
   - Reuse `remainingRetryResourceBudget()` and `TransportRetryPolicy.milliseconds(in:)`.
   - Apply the guard before `sleepBeforeTransportRetry(delay:)` in both transient retry catch branches.
   - Preserve the existing post-sleep `canStartRetryAttempt()` guard.

3. Run focused verification.
   - Run the new test.
   - Run the surrounding `NetworkPipelineTests` retry filter.

4. Close the issue.
   - Mark acceptance criteria complete.
   - Record verification commands and completion notes.
