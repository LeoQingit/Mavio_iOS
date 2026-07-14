# Missing-Token Late Cancellation Design

Status: approved

## Goal

Preserve caller cancellation when a protected request is cancelled after missing-token login-required cleanup has been admitted, while allowing the admitted session transition to finish.

## Required Semantics

- Cancellation before cleanup admission remains cancellation and must not require login.
- Once cleanup is admitted, it remains generation-bound and completes token/user clearing, generation advancement, login-required publication, and coordinator bookkeeping.
- Cancellation that arrives while admitted cleanup is running wins as the request result: `CancellationError` on iOS and `CancellationException` on Android.
- A cleanup implementation that throws its own cancellation while the caller remains active is not caller cancellation. The request keeps `invalidRequest` as its primary error and preserves the cleanup failure as diagnostic context.
- Fatal errors, coordinator close semantics, newer-login generation protection, public APIs, and auth retry policy remain unchanged.

## Implementation

Each public `NetworkClient` request owns a short-lived authoritative-failure arbiter. The inner epoch-fenced operation may be cancelled when missing-token cleanup retires its own epoch, but the outer caller context remains the authority for caller cancellation. Once missing-token cleanup is admitted and completes, the app coordinator publishes its `invalidRequest` to the current request arbiter. The outer request wrapper then resolves outcomes in this order:

1. Real outer caller cancellation wins.
2. A published missing-token authoritative failure wins over self-retirement of the inner epoch.
3. Otherwise epoch retirement and the original operation result retain their existing behavior.

The arbiter stores only the specific published failure. It never stores a `Task`/`Job`, is created afresh for every public request including nested calls, and is not implemented by matching error text, stack traces, or every `invalidRequest` value.

Direct coordinator calls have no arbiter. They check native cancellation before cleanup admission and after admitted cleanup completes. A second cancellation checkpoint immediately before transition admission closes the internal pre-admission suspension window.

## Verification

Each platform receives deterministic direct tests for cancellation before and after cleanup admission. A real `NetworkClient` integration test proves that an uncancelled protected request receives `invalidRequest` while login-required cleanup retires its own epoch before transport. Core tests prove caller cancellation precedence, authoritative-failure delivery, nested-request isolation, and absence of retained caller Task/Job state. Existing internal cleanup-cancellation, fatal, close, and newer-login tests remain green.
