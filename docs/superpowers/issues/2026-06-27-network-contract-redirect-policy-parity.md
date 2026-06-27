# Network Test System: Redirect Policy Fixture Parity

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Drive iOS and Android redirect behavior tests from `NetworkContractFixtures/redirect-policy.json`.

## Acceptance criteria

- [ ] Fixture covers same-origin GET follow.
- [ ] Fixture covers same-origin POST no auto-follow.
- [ ] Fixture covers body/upload no auto-follow.
- [ ] Fixture covers cross-origin redirect rejection.
- [ ] Fixture covers external destination redirect rejection.
- [ ] Tests use local fakes or MockWebServer, not real backend.
- [ ] Production changes are limited to redirect decision logic required by fixture cases.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Redirect
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Redirect*'
```

## Blocked by

- `docs/superpowers/issues/2026-06-27-network-contract-fixture-loader.md`
