# Network Test System: Shared Contract Fixture Loader

Status: implemented; Android local verification blocked by missing JDK 17

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Create shared JSON fixture files in the iOS repo and add typed fixture loaders on iOS and Android.

## Acceptance criteria

- [ ] `NetworkContractFixtures/ssrf-hosts.json` exists with `version` and `cases`.
- [ ] `NetworkContractFixtures/header-policy.json` exists with `version` and `cases`.
- [ ] `NetworkContractFixtures/redirect-policy.json` exists with `version` and `cases`.
- [ ] iOS fixture loader resolves `MAVIO_NETWORK_CONTRACT_FIXTURES` first, then repo fallback.
- [ ] Android fixture loader resolves `MAVIO_NETWORK_CONTRACT_FIXTURES` or `mavio.networkContractFixtures` first, then sibling iOS repo fallback.
- [ ] iOS loader smoke test reads all three files.
- [ ] Android loader smoke test reads all three files.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoader
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*ContractFixtureLoader*'
```

## Verification notes

- `swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoader` passes.
- Android loader and smoke test are implemented in `mavio-network`, with `mavio.networkContractFixtures` forwarded to the test JVM.
- `./gradlew :mavio-network:test --tests '*ContractFixtureLoader*'` is blocked locally because this machine cannot locate a Java Runtime/JDK 17.

## Blocked by

None - can start immediately.
