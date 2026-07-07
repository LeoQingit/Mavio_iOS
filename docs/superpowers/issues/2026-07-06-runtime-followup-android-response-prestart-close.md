## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Status: complete

Close the Android OkHttp response ownership gap when caller cancellation wins after `onResponse` receives a `Response` but before the response body collection coroutine starts.

## Acceptance criteria

- [x] Canceling before response body collection starts closes the received `Response`.
- [x] Once collection starts, `ResponseBodyCollector.collect(response)` remains the sole owner that closes the response through `use`.
- [x] Existing redirect, cancellation, upload progress, and response body collection tests still pass.

## Completion notes

- Android `OkHttpNetworkTransport` now uses a response ownership CAS guard around the queued body-collection coroutine.
- Focused regression test: `OkHttpTransportTest.canceling before queued response body collection starts closes response`.
- Verified with focused test and full `OkHttpTransportTest`.
- Spec and code-quality reviewers approved the ownership handoff.

## Blocked by

None.
