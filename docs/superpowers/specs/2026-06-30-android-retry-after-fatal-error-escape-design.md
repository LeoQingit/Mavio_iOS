# Android Retry-After Fatal Error Escape Design

## Goal

Android HTTP status retry handling must preserve the framework rule that fatal JVM `Error` subclasses escape recovery paths unchanged. This closes the small M3 residual introduced when F1 added `Retry-After` HTTP-date parsing via `runCatching`.

## Decisions

- Keep Option A from the user-approved decision: no new public API, no new retry policy type, and no behavioral expansion beyond the exception boundary.
- Replace `runCatching { ... }.getOrNull()` in `TransportRetryPolicy.retryAfterDelay` with an explicit `try`/`catch (error: Exception)` block.
- Let `Error` subclasses thrown by HTTP-date parsing helpers or the injected `clockMillis` propagate unchanged.
- Continue treating recoverable `Exception` instances from invalid HTTP-date parsing as "no usable Retry-After", so the existing exponential retry fallback remains intact.
- Preserve delta-seconds parsing, delay clamping, remaining-budget checks, replay-safety gates, and total attempt budget exactly as they are.

## Non-Goals

- Do not change Android `TokenRefreshCoordinator.close()` or other M1 blocking-close behavior.
- Do not change iOS behavior.
- Do not change URL, host, path, or baseURL validation.
- Do not alter `.replaySafe`, HTTP status retry enablement, Retry-After max delay, or public endpoint APIs.

## Test Strategy

- Add a focused Android unit test around `TransportRetryPolicy.decision(statusCode:headers:endpoint:attempt:remainingLogicalBudget:clockMillis:)`.
- Use HTTP status 503 with an HTTP-date `Retry-After` header and a `clockMillis` lambda that throws a custom `Error`.
- Verify RED first: current `runCatching` swallows the fatal error and returns a retry decision.
- Verify GREEN after the implementation: the exact fatal error type escapes.
- Keep existing contract fixture tests as regression coverage for invalid headers, delta-seconds, clamping, replay gates, and retry budget behavior.
