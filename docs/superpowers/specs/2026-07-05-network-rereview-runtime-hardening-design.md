# Network Rereview Runtime Hardening Design

Status: approved

## Context

The July 5 multi-agent rereview found two production runtime risks and several parity, CI, and tracker cleanup items. URL, host, path, and baseURL input-defense work remains intentionally deferred and is outside this design.

## Goals

- Prevent Android OkHttp transports from retaining calls that complete after active-call registration but before enqueue.
- Prevent iOS app auth cleanup/logout races from resurrecting stale refreshed tokens.
- Align Android `Retry-After` overflow delta-seconds handling with iOS and pin it in shared contract fixtures.
- Restore a complete cross-repo CI pin closure.
- Remove misleading issue metadata and reduce one Android timing-test flake.

## Design

### Android Active Call Cancellation

`OkHttpNetworkTransport.enqueueCallIfOpen` already registers a call before `call.enqueue()` so `close()` can drain in-flight work. If the coroutine completes after registration, the `completed` flag can be true before enqueue and the method returns without unregistering the call. The fix is to treat that branch like a terminal pre-enqueue path: remove the call from `activeCalls`. Cancellation remains owned by the caller cancellation path rather than a raw cancel in this private branch.

### iOS Auth Session Generation

Android stores a session generation in `UserCore` and commits refreshed tokens only if the generation still matches. iOS currently checks coordinator generation before awaiting `userCore.update(token:)`, but the write itself is unconditional. iOS should add the same store-level generation concept to `UserCore` and make `AppAuthSessionCoordinator.commitRefreshedSession` call a conditional update.

### Retry-After Overflow Parity

iOS treats non-negative decimal integers that overflow native integer parsing as an oversized delta and clamps them to the 5 second server-delay cap. Android should do the same. The shared `retry-http-status.json` fixture should add this overflow case so both platforms lock the behavior.

### CI Pins And Tracker State

iOS should pin Android root to the current reviewed Android root commit so the bidirectional CI closure is complete. Stale local issue files should be marked complete or superseded so issue-driven agents do not pick obsolete work.

### Flaky Timeout Test

The Android redirect timeout regression test should stop depending on a narrow real `Thread.sleep(80)` delay. Prefer a deterministic hook or a less scheduler-sensitive assertion while preserving the regression signal that redirected attempts use the remaining per-call budget.

## Verification

- TDD red/green for each behavior change.
- iOS focused `NetworkWiringTests` and relevant SwiftPM auth/retry tests.
- Android focused `OkHttpTransportTest`, `NetworkPipelineTest`, and retry fixture tests.
- CI validators and fixture mirror validation.
- Final read-only multi-agent review.
