Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Restore Android shared contract fixture test health and align Android non-followed redirect response semantics with the shared iOS contract. Android should read the real sibling iOS fixture files, assert meaningful fixture coverage, and return empty retained bodies for redirect responses that the transport intentionally does not follow.

## Acceptance criteria

- [x] `ContractFixtureLoaderTest` asserts version and minimum real fixture case counts instead of requiring empty fixtures.
- [x] `RedirectPolicyContractFixtureTest` passes against `NetworkContractFixtures/redirect-policy.json`.
- [x] Android non-followed redirect responses retain status and headers but expose an empty body.
- [x] Focused `:mavio-network:test` runs for contract loader and redirect policy pass.

## Blocked by

None - can start immediately.

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android network submodule commit: `2826a919ea2d9ac6a470532ce9f8f8b50cd35e97`.
- Android root submodule pointer commit: `e3d4b90`.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.RedirectPolicyContractFixtureTest --tests com.mavio.network.OkHttpTransportTest --rerun-tasks`
- Spec review: PASS.
- Code quality review: no Critical, Important, or Minor findings.
