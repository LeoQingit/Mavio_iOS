# Network Test System: SSRF Fixture Parity

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Drive iOS and Android external-destination/SSRF tests from `NetworkContractFixtures/ssrf-hosts.json`.

## Acceptance criteria

- [ ] Fixture includes loopback, link-local, private IPv4, IPv4-mapped IPv6, and `192.88.99.1`.
- [ ] iOS test fails if any blocked fixture host is accepted.
- [ ] Android test fails if any blocked fixture host is accepted.
- [ ] Any production change is limited to the guard behavior required by fixture cases.
- [ ] Host lists are not duplicated in platform-specific tests after the fixture driver exists.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter ExternalDestination
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*ExternalDestination*'
```

## Blocked by

- `docs/superpowers/issues/2026-06-27-network-contract-fixture-loader.md`
