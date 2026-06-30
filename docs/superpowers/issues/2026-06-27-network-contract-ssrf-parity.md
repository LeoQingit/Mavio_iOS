# Network Test System: SSRF Fixture Parity

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Drive iOS and Android external-destination/SSRF tests from `NetworkContractFixtures/ssrf-hosts.json`.

## Acceptance criteria

- [x] Fixture includes loopback, link-local, private IPv4, IPv4-mapped IPv6, and `192.88.99.1`.
- [x] iOS test fails if any blocked fixture host is accepted.
- [x] Android test fails if any blocked fixture host is accepted.
- [x] Any production change is limited to the guard behavior required by fixture cases.
- [x] Host lists are not duplicated in platform-specific tests after the fixture driver exists.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter ExternalDestination
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*ExternalDestination*'
```

## Verification notes

- Initial iOS fixture driver failed on `192.88.99.1`, proving the fixture caught the known parity gap.
- iOS guard now rejects `192.88.99.0/24`.
- `swift test --package-path Packages/MavioNetwork --filter ExternalDestinationContractFixture` passes.
- `swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests/testExternalDestination` passes.
- Android fixture driver is implemented and verified with explicit JDK 17:
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoader*' --tests '*Header*' --tests '*Redirect*' --tests '*SSRF*'` passes.

## Blocked by

None.
