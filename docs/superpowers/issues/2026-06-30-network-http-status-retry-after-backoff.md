# Network HTTP Status Retry-After Backoff

Status: complete

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, F1.

Spec: `docs/superpowers/specs/2026-06-30-network-http-status-retry-after-backoff-design.md`

Plan: `docs/superpowers/plans/2026-06-30-network-http-status-retry-after-backoff.md`

## What to build

Make both iOS and Android retry replay-safe HTTP `429` and `503` responses with bounded server-directed backoff while preserving one shared retry budget, existing replay-safety gates, and zero new public API.

## Acceptance criteria

- [x] HTTP `429` and `503` can retry before terminal HTTP failure when the endpoint is replay-safe.
- [x] GET/plain endpoints retry automatically; POST/body/upload endpoints require existing replay-safe and retry policy gates.
- [x] `transportRetryPolicy.disabled` disables HTTP status retry.
- [x] HTTP status retry shares the same total three-attempt budget as transient transport retry.
- [x] `Retry-After` supports delta-seconds and HTTP-date formats.
- [x] Invalid, negative, or over-budget `Retry-After` values fall back or fail according to the design.
- [x] Retry sleep is cancellable on both platforms.
- [x] A shared contract fixture covers status/method/replay policy, Retry-After parsing, and budget behavior.
- [x] Focused iOS and Android tests pass.

## Verification

- iOS: `swift test --package-path Packages/MavioNetwork`
- Android: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew test`

## Completion notes

- 2026-06-30 final verification:
  - iOS `swift test --package-path Packages/MavioNetwork` passed: 401 tests, 0 failures.
  - Android `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test` passed: `BUILD SUCCESSFUL`.
- Shared `retry-http-status.json` fixtures are consumed by both platforms.
- URL/host/path/baseURL input-defense work remains out of scope and deferred separately.

## Blocked by

None - can start immediately.
