# Android Failure Continuation Transient Rejection

Status: complete

## What to build

Give failed continuation publication the same single bounded transient
`completeResume` retry already used by successful publication. Limit both
publication paths to retrying `RejectedExecutionException`; any other
`Throwable` keeps the existing fatal-report or caller-contract-failure behavior.

## Acceptance criteria

- [x] One transient dispatcher rejection cannot strand a failed request.
- [x] Success and failure publication retry only `RejectedExecutionException` once.
- [x] Non-rejection and fatal dispatcher failures attempt publication exactly once.
- [x] Persistent dispatcher rejection remains caller-contract failure under Option A.
- [x] No fallback dispatcher, thread, queue, internal coroutine API, or public API is added.
- [x] Failure cause and cancellation semantics remain unchanged.

## Verification

- The success and failure tests hold MockWebServer completion behind a latch, then run a marker
  on the request's single-thread dispatcher before releasing the response or failure. This proves
  `suspendCancellableCoroutine` is genuinely suspended before publication begins.
- RED: fatal dispatcher failures reached a second `completeResume` attempt on both publication
  paths, failing the bounded attempt-count assertions.
- GREEN: only `RejectedExecutionException` retries the already-reserved token once. Fatal
  dispatcher failures are reported and attempted once; the transient rejection tests still
  recover, and failed publication preserves the intercepted `IOException` identity as
  `NetworkError.RequestFailed.cause`.
- The four focused publication tests and the full `OkHttpTransportTest` class pass.

## Files

- `mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- `mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
