# Network Retry Idempotency Shared Fixtures

Status: closed

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Create shared fixtures for retry/replay/idempotency behavior and drive both iOS and Android tests from them.

## Acceptance criteria

- [x] Fixture covers automatic GET/plain retry.
- [x] Fixture covers POST/body no retry by default.
- [x] Fixture covers explicit replay-safe POST/body retry.
- [x] Fixture covers upload replay behavior.
- [x] iOS and Android drivers consume the same fixture.

## Resolution

Implemented a shared retry/idempotency contract fixture at `NetworkContractFixtures/retry-idempotency.json`.

Added fixture-driven tests on both platforms:

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- iOS package commit `ac1a6fd`: registers `retry-idempotency.json` and drives `NetworkClient` retry behavior from the shared fixture.
- Android package commit `70b79b9`: drives `NetworkClient` retry behavior from the same shared fixture.

The fixture covers automatic GET/plain retry, default POST/body no-retry, explicit replay-safe POST/body retry, and replay-safe `uploadData` retry with the same bytes captured on both attempts.

Reviewed by spec and code-quality subagents. Code-quality feedback required iOS fixture parsing to fail hard on unsupported method/task/policy values instead of falling back to `.get`; that fix was applied before closure.

Verified on 2026-06-29:

```bash
swift test --package-path Packages/MavioNetwork --filter Retry
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew :mavio-network:test --tests '*Retry*' --rerun-tasks
```

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Retry
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Retry*'
```
