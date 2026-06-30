# Android Fatal JVM Errors Escape Network Recovery Design

## Goal

Android network framework recovery paths must treat fatal JVM `Error` subclasses as unrecoverable runtime failures, not as business/network errors that can be wrapped, logged as recoverable failures, or retried.

## Decisions

- Use JVM/Kotlin first principles: application recovery paths catch `Exception`, not arbitrary `Throwable`.
- Preserve explicit `CancellationException` handling because coroutine cancellation is control flow and already has dedicated tests.
- Preserve existing `NetworkError` behavior. Existing `NetworkError.RequestFailed`, `NetworkError.DecodingFailed`, HTTP, auth, and cancellation semantics must remain unchanged.
- Change the request execution transport catch path so non-`NetworkError` `Exception` instances continue to become `NetworkError.RequestFailed`, while `Error` subclasses escape unchanged.
- Change `ResponseDecoder.decode` so decoder `Exception` instances continue to become `NetworkError.DecodingFailed`, while `Error` subclasses escape unchanged.
- Change token refresh failure wrapping so refresh load `Exception` instances can retry and become `TokenRefreshFlightError`, while `Error` subclasses escape unchanged and do not consume refresh retry attempts.
- Change token refresh commit wrapping so commit `Exception` instances continue to become commit-stage `TokenRefreshFlightError`, while `Error` subclasses escape unchanged.
- Treat fatal `Error` instances carried as `TokenRefreshFlightError.underlying` as fatal before proactive refresh fallback, reactive refresh fallback, failure reporting, or terminal unauthorized decisions.
- Keep cleanup-only `Throwable` catches where they are required to complete deferred state or preserve cancellation cleanup, but do not let those catches convert fatal `Error` instances into business failures.

## Non-Goals

- Do not redesign token refresh single-flight lifecycle.
- Do not change Android `close()` blocking behavior; that is tracked separately as M1.
- Do not add Retry-After or 429/503 backoff; that is tracked separately as F1.
- Do not change replay policy or `.replaySafe`; that is tracked separately as F2.
- Do not change iOS behavior in this slice.

## Test Strategy

- Add a pipeline test where `ScriptedTransport` throws `OutOfMemoryError`; assert the exact fatal error instance escapes and transport is invoked once.
- Add a pipeline test where a custom `ResponseDecoder` throws `OutOfMemoryError`; assert the exact fatal error instance escapes and is not converted to `NetworkError.DecodingFailed`.
- Add a token refresh test where the refresh loader throws `OutOfMemoryError`; assert the exact fatal error instance escapes and the loader is called once.
- Add a token refresh test where commit throws a fatal `Error`; assert it escapes directly and is not wrapped as commit-stage `TokenRefreshFlightError`.
- Add pipeline tests where `TokenRefreshFlightError.underlying` is fatal; assert proactive refresh does not fall back to a current token and reactive refresh does not become terminal unauthorized.
- Run focused tests first for RED/GREEN, then run the Android network module test suite.
