# Android OkHttp Dispatcher-Bound Response Collection

Status: complete
Type: AFK

## What to build

Keep Android OkHttp asynchronous calls inside their configured global and per-host Dispatcher slots until response-body collection has completed or the response has been closed. Remove the independent response-body coroutine lifecycle while preserving cancellation, close, body-limit, redirect, and fatal-error behavior.

## Acceptance criteria

- [x] A slow response body retains its OkHttp Dispatcher slot until collection or closure terminates.
- [x] Same-host active body reads respect `Dispatcher.maxRequestsPerHost`.
- [x] Caller cancellation and transport close release the response and allow queued requests to proceed.
- [x] Response ownership remains singular and all terminal paths close the response.
- [x] Continuations resume at most once and cancellation/fatal error classifications remain unchanged.
- [x] Obsolete response-body scope, job, dispatcher injection, and lifecycle tests are removed or replaced by behavior tests.
- [x] Focused transport tests and the full Android core test suite pass.

## Blocked by

None - can start immediately.

## Design

See `docs/superpowers/specs/2026-07-11-android-okhttp-dispatcher-body-lifetime-design.md`.

## Completion evidence

- Android core commits: `4410590`, `e47e7ed`, and `e248a3b`; Android parent gitlink commit: `1337c9c`.
- RED: the original launch-and-return implementation admitted the second same-host request while the first body was blocked (`requestCount` was `2`, expected `1`).
- GREEN: response collection now runs synchronously inside `Callback.onResponse`, with OkHttp Dispatcher as the only concurrency budget.
- Mutation checks: launch-and-return failed the slot-retention and cancellation tests; disabling the close cancellation path timed out the close test. All mutants were reverted.
- Runtime tests prove per-host slot retention, cancellation release after an outstanding socket read, and transport-close drainage to zero running/queued calls.
- Full verification: module `test --rerun-tasks` passed; repository `:mavio-network:check --rerun-tasks` passed including coverage verification and required network tests.
- Final fresh-agent reviews passed with no P1/P2 findings. The forced full suite executed 521 tests with 0 failures and 1 environment-dependent real-backend smoke test skipped.
