# Prevent Android 503 Retry-After from crashing the process

Status: complete
Type: AFK
Priority: P1

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-retry-after-overflow-process-crash.md`

## Problem

OkHttp 4.12 parses a `503 Retry-After` value inside its follow-up interceptor.
An otherwise valid decimal value larger than `Int.MAX_VALUE`, such as
`2147483648`, throws `NumberFormatException`. The transport callback observes a
mapped request failure, but OkHttp then rethrows the original throwable on its
dispatcher thread. Under the normal Android uncaught-exception policy this can
terminate the process.

The existing network interceptor hides only a zero-valued header. It therefore
prevents OkHttp's immediate retry for `0`, but still exposes every other
`Retry-After` value to dependency-owned parsing and retry behavior.

## Decision

For every 503 response, hide every `Retry-After` value from OkHttp's follow-up
interceptor and restore the exact ordered values only after that interceptor has
finished. The Mavio retry policy remains the sole parser and retry-budget owner.
Strip any server-supplied internal preservation header before using it.

This is an Android transport containment fix. It preserves the existing public
API and the shared iOS/Android retry-policy semantics.

## Acceptance criteria

- [x] A real default-transport regression test proves the current overflow case
  reaches an uncaught `NumberFormatException` before the production fix.
- [x] `503` values `0`, `1`, `2147483647`, `2147483648`, malformed text, and an
  HTTP date each yield exactly one HTTP request, preserve the response header,
  and produce no uncaught exception.
- [x] Multiple `Retry-After` values retain their order, and a server-supplied
  internal preservation header cannot fabricate or replace the public header.
- [x] Non-503 responses retain their ordinary header behavior.
- [x] The regression test is part of `requiredNetworkTests`; focused, transport,
  full nested-module, required, and `check` gates pass.
- [x] Independent runtime and test reviewers report no unresolved finding.

## Exclusions

- No OkHttp dependency upgrade as the correctness mechanism.
- No iOS implementation change.
- No public retry-policy or endpoint API change.
- No change to retry delay parsing, clamping, cancellation, or attempt budgets.

## Evidence

- Test-only RED against the prior production source captured an uncaught OkHttp
  dispatcher `NumberFormatException` for `Retry-After: 2147483648` while the
  ordinary transport path reported failure. A second RED captured the same
  escape as `IllegalArgumentException` for a lenient `U+0080` response value.
- The final required matrix covers zero, positive, `Int.MAX_VALUE`, overflow,
  malformed ASCII, HTTP-date, and lenient obs-text values. Additional controls
  cover ordered duplicates, private-marker spoofing, non-503 behavior, and a
  replayable POST that remains a single request with an unchanged body.
- Final verification: primary regression GREEN, `OkHttpTransportTest` 101/101,
  nested tests 677 with zero failures, `requiredNetworkTests` 74/74, coverage
  checks, and `check` GREEN.
- Runtime review first found the strict header-revalidation escape. After the
  lenient header-builder fix, runtime and test-quality delta reviews both
  returned `0 Critical / 0 Important / 0 Minor`.
- Android nested commit `b21c236`; parent gitlink commit `16d4f84`.
- Report: `.superpowers/sdd/2026-07-15-android-retry-after-overflow-process-crash-report.md`.
