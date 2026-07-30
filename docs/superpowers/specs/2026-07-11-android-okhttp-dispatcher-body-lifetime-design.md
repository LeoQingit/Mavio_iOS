# Android OkHttp Dispatcher Body Lifetime Design

Date: 2026-07-11

## Goal

Keep each Android asynchronous request inside its OkHttp Dispatcher global and per-host concurrency slot until its response body has been fully collected or closed.

## Problem

`OkHttpNetworkTransport.onResponse` currently launches response-body collection on a separate coroutine scope and returns immediately. OkHttp treats the asynchronous call as finished when the callback returns, so its Dispatcher slot is released while the `Response`, connection, and body-reading job are still active.

With many slow or large responses, open bodies and body-reading jobs are therefore bounded only by caller concurrency rather than `Dispatcher.maxRequests` and `maxRequestsPerHost`. This can amplify memory, connection, socket, and file-descriptor pressure in production.

## Accepted Design

### Dispatcher ownership

`onResponse` will call the existing synchronous `ResponseBodyCollector.collect` directly. The callback returns only after collection reaches one terminal outcome:

- complete body collection;
- response-body limit termination;
- caller cancellation;
- transport close;
- read failure or fatal JVM error.

Because OkHttp retains the asynchronous-call slot until `onResponse` returns, response body lifetime and Dispatcher admission become one ownership boundary again.

### Removed secondary lifecycle

`OkHttpNetworkTransport` will remove the response-body collection `CoroutineScope`, `SupervisorJob`, per-attempt collection `Job`, and injected body dispatcher. There will be no second scheduler or independent body-job registry.

The test-only `responseBodyDispatcher` injection is internal and will be removed with the obsolete queued-job tests. No public API changes.

### Cancellation and close

Continuation cancellation and transport `close()` continue to cancel the active OkHttp `Call`. A blocking Okio body read then exits through its existing failure path. `ResponseBodyCollector.collect` retains `response.use`, so every success, limit, cancellation, and exception path closes the response.

No lifecycle or enqueue lock is held while reading the body. Active-call cleanup and continuation resumption remain exactly once.

### Error handling

- Cancellation remains `CancellationException` and is not wrapped as an ordinary request failure.
- Existing `NetworkError` values remain unchanged.
- Fatal JVM `Error` values retain fatal precedence and are never converted into retryable failures.
- Redirect handling remains unchanged and still closes redirect responses before returning.

## Runtime Outcomes

- A slow first response body keeps its Dispatcher global/per-host slot.
- A second same-host request waits until the first body completes, fails, or is cancelled.
- Cancelling or closing the first request releases its response and allows the queued request to proceed.
- Global/per-host fairness and limits remain owned solely by OkHttp configuration.
- Callback threads may block while reading a body; this is the intended OkHttp asynchronous callback contract and avoids cross-thread ownership transfer.

## Testing

1. A real MockWebServer test sets `maxRequestsPerHost = 1`, holds the first response body open, starts a second same-host request, and proves the second request does not reach the server until the first body terminates.
2. A cancellation variant proves cancelling the first request closes its body, releases the slot, and permits the queued second request.
3. Transport-close coverage proves a blocked body read terminates without hanging or double-resuming its continuation.
4. Existing response-limit, redirect, fatal-error, cancellation, upload-progress, and close tests remain green.
5. A temporary mutant that restores launch-and-return body collection must make the same-host Dispatcher test fail.
6. The focused transport suite and full Android core suite run with leak/resource checks already present in the test harness.

## Non-Goals

- iOS changes; URLSession does not use OkHttp Dispatcher slots.
- Custom global/per-host semaphores or a second concurrency policy.
- Public transport API changes.
- URL, host, path, or baseURL input-defense changes.
- TLS pinning, timeout policy, retry policy, response-size policy, or retained error-body changes.

## Acceptance Criteria

- An OkHttp asynchronous call does not release its Dispatcher slot before response collection or closure finishes.
- The number of active slow same-host body reads respects `maxRequestsPerHost`.
- Cancellation and transport close promptly release the response and Dispatcher slot.
- Response ownership is singular and every terminal path closes it exactly once.
- Continuations resume at most once and fatal/cancellation classifications remain unchanged.
- No secondary response-body coroutine lifecycle or public API is introduced.
