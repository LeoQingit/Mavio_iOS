# Make iOS progress delivery and cancellation mutually ordered

Status: complete

## What to build

Give callback start and cancellation a single ordering point so a callback cannot begin after cancellation completes, and define success ownership once terminal delivery begins.

## Acceptance criteria

- [x] Cancellation before callback start suppresses that callback.
- [x] Terminal callback start makes committed success authoritative instead of returning both `1.0` and cancellation.
- [x] Reentrant cancellation does not deadlock.
- [x] Bounded mailbox and explicit queue semantics remain intact.

## Implementation

- The final callback-admission step and terminal success ownership are decided under the relay's existing lock.
- Cancellation that wins before admission clears pending delivery and wakes the default-queue waiter with cancellation.
- Once terminal delivery is admitted, cancellation cannot turn the committed response into a simultaneous `1.0` plus `CancellationError`; the caller waits for terminal delivery and returns success.
- User callbacks still run outside the lock, so reentrant cancellation cannot deadlock.
- Non-cancellation failures drain already-queued default callbacks; cancellation and explicit callback queues retain suppression semantics.

## TDD evidence

- RED A: after the old `canStart` check, cancellation completed but both a dequeued intermediate callback (`0.5`) and terminal callback (`1.0`) still ran.
- GREEN A: `testDefaultIntermediateProgressCancellationWinsBeforeDeliveryPermit` and `testDefaultTerminalProgressCancellationWinsBeforeDeliveryPermit` deliver no callback when cancellation owns the permit.
- RED B: after terminal `1.0` started, caller cancellation completed the send early and the public `send` path threw `CancellationError`.
- GREEN B: `testStartedTerminalProgressOwnsCommittedSuccessAgainstCallerCancellation` keeps the caller pending until terminal delivery finishes, then returns the decoded response successfully.
- RED C: after default progress became asynchronous, non-cancellation HTTP failure revoked queued `0.0` and `0.5` delivery; the isolated upload-progress contract fixture timed out and observed `[]` instead of `[0.0, 0.5]`.
- GREEN C: non-cancellation failure drains the default relay before rethrowing while cancellation and explicit queues still revoke pending delivery; the isolated upload-progress contract fixture passes.
- RED D: the cancelled-progress fixture required `[0.0]`, but cancellation can validly win before that queued callback's admission and produce `[]`.
- GREEN D: the fixture test accepts either lock-linearized cancellation ordering while keeping every non-cancelled fixture value exact.
- Reentrant coverage: intermediate and terminal callbacks can cancel the relay without deadlock.
- Focused acceptance reruns: all 5 cancellation/admission/ownership tests passed independently.
- `NetworkPipelineTests`: 260 tests, 0 failures.
- Isolated `RuntimeContractFixtureTests/testUploadProgressMatchesSharedFixtures`: 1 test, 0 failures.
- Full `swift test`: 614 tests, 4 unrelated timeout assertions in
  `ManagedSessionCollectorPublicationTests`; the isolated out-of-scope suite remains
  red with 1 failure in 11 tests, while all progress-owned tests pass.
- `git diff --check`: passed.

## Files

- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- `Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- `docs/superpowers/issues/2026-07-12-ios-progress-delivery-cancellation-owner.md`

## Blocked by

None.

## 2026-07-13 follow-up

Cancellation during the default-queue drain for a non-cancellation failure can be lost. The drain must wake promptly, cancel queued delivery, and surface `CancellationError` without changing committed-success or fatal ownership.

### Follow-up evidence

- RED: `testCancellationInterruptsDefaultProgressDrainAfterHTTPFailure` stayed blocked until the admitted `0.0` callback was released, returned the prior HTTP 500, and then delivered queued `0.5` progress.
- GREEN: cancellation now revokes the relay and resumes the failure-drain waiter immediately; the send returns `CancellationError` before the blocked callback is released and queued `0.5` is suppressed.
- The focused regression passed 20 consecutive runs.
- Focused arbitration controls passed: committed terminal success, pre-admission terminal cancellation, ordinary queued failure behavior, and upload HTTP failure behavior.
- `NetworkPipelineTests`: 267 tests, 0 failures.
- Package-local `git diff --check`: passed.
