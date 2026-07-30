# Android Retry-After Fatal Error Escape

Status: complete

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, M3 residual after F1 HTTP status retry.

Related issue: `docs/superpowers/issues/2026-06-30-android-fatal-jvm-errors-escape-network-recovery.md`

Spec: `docs/superpowers/specs/2026-06-30-android-retry-after-fatal-error-escape-design.md`

Plan: `docs/superpowers/plans/2026-06-30-android-retry-after-fatal-error-escape.md`

## What to build

Android `Retry-After` parsing for HTTP 429/503 retry decisions must not convert fatal JVM `Error` instances into normal parse misses that fall back to exponential retry. Recoverable parsing failures should keep the existing fallback behavior.

## Acceptance criteria

- [x] A fatal `Error` thrown by the injected `clockMillis` while parsing HTTP-date `Retry-After` escapes unchanged.
- [x] Invalid or unparseable `Retry-After` values still fall back to the existing exponential retry delay.
- [x] Existing delta-seconds `Retry-After` behavior remains unchanged.
- [x] No public API, replay policy, URL/host/path/baseURL, or retry budget changes are introduced.
- [x] Focused Android network test proves the fatal path fails before implementation and passes after.
- [x] Android network module tests pass.

## Blocked by

None - can start immediately.

## Verification

- RED: worker ran `./gradlew :mavio-network:test --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest.retry after fatal clock error escapes without fallback retry'`; it failed before the production fix because `runCatching` swallowed the fatal `Error` and returned a retry decision.
- GREEN focused: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest.retry after fatal clock error escapes without fallback retry'` passed.
- GREEN regression: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test` passed.

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android nested network commit: `28536d0680aa48779105893ee09d9813681ed92b`.
- `TransportRetryPolicy.retryAfterDelay` now catches `Exception` for recoverable HTTP-date parse failures instead of using `runCatching`, so JVM fatal `Error` subclasses escape unchanged.
