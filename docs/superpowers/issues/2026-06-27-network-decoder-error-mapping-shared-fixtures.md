# Network Decoder Error Mapping Shared Fixtures

Status: closed

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Create shared fixtures for response decoding and error mapping parity across iOS and Android.

## Acceptance criteria

- [x] Fixture covers success JSON decode.
- [x] Fixture covers empty response decode.
- [x] Fixture covers backend error envelope mapping.
- [x] Fixture covers invalid JSON mapping.
- [x] Fixture covers cancellation preservation.
- [x] iOS and Android drivers consume the same fixture.

## Resolution

Implemented a shared decoder/error mapping fixture at `NetworkContractFixtures/decoder-error-mapping.json`.

Added fixture-driven tests on both platforms:

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- iOS package commit `3c977d9`: registers `decoder-error-mapping.json` and drives `NetworkClient` response decode/error mapping from the shared fixture.
- Android package commit `93b8b63`: drives `NetworkClient` response decode/error mapping from the same shared fixture.

The fixture covers JSON success decode, empty success decode, Mavio backend envelope mapping, invalid JSON mapping to decoding failure, and decoder cancellation preservation. Drivers assert only cross-platform canonical behavior and validate `mode == "pipeline"` to prevent silent schema drift.

Reviewed by spec and code-quality subagents. Code-quality feedback required both drivers to validate the fixture `mode` field; that fix was applied before closure.

Verified on 2026-06-29:

```bash
swift test --package-path Packages/MavioNetwork --filter Decoder
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew :mavio-network:test --tests '*Decoder*' --rerun-tasks
```

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Decoder
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Decoder*'
```
