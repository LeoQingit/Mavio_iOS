# Network Decoder Error Mapping Shared Fixtures

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Create shared fixtures for response decoding and error mapping parity across iOS and Android.

## Acceptance criteria

- [ ] Fixture covers success JSON decode.
- [ ] Fixture covers empty response decode.
- [ ] Fixture covers backend error envelope mapping.
- [ ] Fixture covers invalid JSON mapping.
- [ ] Fixture covers cancellation preservation.
- [ ] iOS and Android drivers consume the same fixture.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Decoder
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Decoder*'
```
