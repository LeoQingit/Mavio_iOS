# Network Query Encoding Parity Fixtures

Status: complete

## Parent

Review: 2026-06-28 Claude/Codex red-team network framework audit.

## What to build

Add shared query-encoding contract fixtures that lock the byte-level query string emitted by iOS and Android for the same endpoint query items. Current production endpoints do not appear to depend on complex query values, but the two implementations use different encoding paths and need a golden contract before query-heavy endpoints are added.

## Acceptance criteria

- [x] Shared fixtures cover reserved characters, spaces, plus signs, slashes, question marks, equals signs, repeated names, empty values, and nil/missing values where supported.
- [x] iOS tests assert the exact percent-encoded query string emitted for each fixture.
- [x] Android tests assert the exact percent-encoded query string emitted for each fixture.
- [x] Query encoding has no intentional platform-difference fixture cases.
- [x] iOS and Android assert that shared fixture expected query bytes are equal across platforms.

## Blocked by

- None - can start immediately

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Query
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Query*' --tests '*EndpointPreparation*'
```

## Completion notes

- Added shared fixture `NetworkContractFixtures/query-encoding.json` with aligned cases.
- Covered spaces, plus signs, full reserved characters, slashes, question marks, equals signs, ampersands, repeated names, empty values, JSON null values, and missing values.
- Added iOS fixture-driven exact `percentEncodedQuery` assertions in `QueryEncodingContractFixtureTests`.
- Added Android fixture-driven exact `rawQuery` assertions in `QueryEncodingContractFixtureTest`.
- Fourth-round follow-up changed the decision from documenting differences to runtime parity. iOS now percent-encodes query item names and values with the same RFC 3986 unreserved-only policy used by Android, while preserving existing raw signed external URL query bytes when appending endpoint query items.
- Both platforms reject future shared query fixtures that reintroduce `platformDifferenceReason` or unequal iOS/Android expected query bytes.
- TDD evidence: both new fixture drivers failed while `query-encoding.json` was missing, then passed after the shared fixture was added.
- Fourth-round TDD evidence: iOS failed against the updated canonical fixture while URLComponents still left reserved query characters unescaped, then passed after the runtime encoder was aligned.
- Review evidence: first spec/code review found incomplete reserved-character coverage; follow-up review confirmed the P1 was closed and reported no blocking issues.
- Verified on 2026-06-28:
  - `swift test --package-path Packages/MavioNetwork --filter Query`
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*Query*' --tests '*EndpointPreparation*' --rerun-tasks`
