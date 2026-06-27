# Network Retry Idempotency Shared Fixtures

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Create shared fixtures for retry/replay/idempotency behavior and drive both iOS and Android tests from them.

## Acceptance criteria

- [ ] Fixture covers automatic GET/plain retry.
- [ ] Fixture covers POST/body no retry by default.
- [ ] Fixture covers explicit replay-safe POST/body retry.
- [ ] Fixture covers upload replay behavior.
- [ ] iOS and Android drivers consume the same fixture.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Retry
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Retry*'
```
