# Runtime Cancellation, Close, And Gate Governance Design

## Scope

This batch closes two public runtime gaps and four test/governance gaps found by the 2026-07-14 multi-agent audit. It does not change public APIs, retry policy, endpoint encoding, timeout policy, input defenses, upload size policy, TLS policy, or the previously deferred privacy surfaces.

## Runtime semantics

### iOS terminal failure publication

A direct package client without an epoch lease must still arbitrate terminal HTTP/backend failure against current caller cancellation. Classification and existing cleanup may complete, but a cancellation that wins before the terminal error is published is returned as `CancellationError`. Active callers continue to receive the classified network error.

### Android public refresh loading

`CoordinatedAuthSession.loadRefreshedSession()` is lifecycle-bound. Closed sessions reject before invoking the callback. If close wins while the callback is suspended, the returned staged result is discarded exactly once in `NonCancellable` context and the call returns native close cancellation. Ordinary discard failure is secondary evidence; JVM fatal failure remains fatal.

### Android logging

Network observation is non-authoritative. One recorder helper contains ordinary injected logger exceptions for every event type. It must not contain direct or wrapped JVM fatal errors.

## Governance semantics

The upload progress executor's test-only idle barrier uses one monotonic 5-second deadline and reports its work counters and executor state on timeout. Required-test registries retain only independent linearization sentinels, with exact-name mirrors kept synchronized. Android direct-owner terminal invalidation keeps the current close-wins teardown policy; a deterministic test and contract text lock that decision without adding production synchronization.

## Testing

Each behavior is implemented by a red-green tracer bullet. iOS and Android runtime tasks can proceed concurrently. Registry changes run after the runtime test names are stable. Final verification runs focused tests, required-test gates, module suites, script validators, and independent code review.
