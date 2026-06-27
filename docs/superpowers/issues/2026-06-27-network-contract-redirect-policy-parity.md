# Network Test System: Redirect Policy Fixture Parity

Status: implemented; Android local verification blocked by missing JDK 17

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

## Verification notes

- Shared fixture covers same-origin GET follow, same-origin POST no-follow, body POST no-follow, uploadData POST no-follow, and cross-origin GET no-follow.
- `swift test --package-path Packages/MavioNetwork --filter RedirectPolicyContractFixture` passes.
- `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testDefaultManagedSession` passes.
- Android fixture driver is implemented but local Gradle execution is blocked by missing Java Runtime/JDK 17.

## Blocked by

None - implementation is present; Android local execution needs JDK 17.
