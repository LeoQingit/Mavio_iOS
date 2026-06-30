# Network Test System: Header Policy Fixture Parity

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Drive iOS and Android header policy tests from `NetworkContractFixtures/header-policy.json`, using the new backend document headers only.

## Acceptance criteria

- [x] Fixture covers protected, public, upload, and external destination endpoints.
- [x] Fixture states required new headers.
- [x] Fixture states old headers that must be absent.
- [x] iOS tests fail if old headers are emitted.
- [x] Android tests fail if old headers are emitted.
- [x] Implementation changes, if needed, happen in central header policy code.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Header
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test :mavio-app-networking:test --tests '*Header*'
```

## Verification notes

- Shared fixture now covers protected Mavio, public Mavio, Mavio upload, and external destination endpoints.
- Fixture asserts new document headers are present and retired headers are absent.
- `swift test --package-path Packages/MavioNetwork --filter HeaderPolicyContractFixture` passes.
- `swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests/testMavio` passes.
- Android fixture driver is implemented and verified with explicit JDK 17:
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoader*' --tests '*Header*' --tests '*Redirect*' --tests '*SSRF*'` passes.
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test` passes.
  - `./gradlew :mavio-app-networking:test --tests '*Header*'` returns "No tests found" because the module has no header-named test; full module tests were used for module-level regression coverage.

## Blocked by

None.
