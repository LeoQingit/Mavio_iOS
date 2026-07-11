# Android OkHttp Dispatcher-Bound Response Collection

Status: ready-for-agent
Type: AFK

## What to build

Keep Android OkHttp asynchronous calls inside their configured global and per-host Dispatcher slots until response-body collection has completed or the response has been closed. Remove the independent response-body coroutine lifecycle while preserving cancellation, close, body-limit, redirect, and fatal-error behavior.

## Acceptance criteria

- [ ] A slow response body retains its OkHttp Dispatcher slot until collection or closure terminates.
- [ ] Same-host active body reads respect `Dispatcher.maxRequestsPerHost`.
- [ ] Caller cancellation and transport close release the response and allow queued requests to proceed.
- [ ] Response ownership remains singular and all terminal paths close the response.
- [ ] Continuations resume at most once and cancellation/fatal error classifications remain unchanged.
- [ ] Obsolete response-body scope, job, dispatcher injection, and lifecycle tests are removed or replaced by behavior tests.
- [ ] Focused transport tests and the full Android core test suite pass.

## Blocked by

None - can start immediately.

## Design

See `docs/superpowers/specs/2026-07-11-android-okhttp-dispatcher-body-lifetime-design.md`.
