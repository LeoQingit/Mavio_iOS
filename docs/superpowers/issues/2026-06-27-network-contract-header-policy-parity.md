# Network Test System: Header Policy Fixture Parity

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Drive iOS and Android header policy tests from `NetworkContractFixtures/header-policy.json`, using the new backend document headers only.

## Acceptance criteria

- [ ] Fixture covers protected, public, upload, and external destination endpoints.
- [ ] Fixture states required new headers.
- [ ] Fixture states old headers that must be absent.
- [ ] iOS tests fail if old headers are emitted.
- [ ] Android tests fail if old headers are emitted.
- [ ] Implementation changes, if needed, happen in central header policy code.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Header
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test :mavio-app-networking:test --tests '*Header*'
```

## Blocked by

- `docs/superpowers/issues/2026-06-27-network-contract-fixture-loader.md`
