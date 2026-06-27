Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Restore Android shared contract fixture test health and align Android non-followed redirect response semantics with the shared iOS contract. Android should read the real sibling iOS fixture files, assert meaningful fixture coverage, and return empty retained bodies for redirect responses that the transport intentionally does not follow.

## Acceptance criteria

- [ ] `ContractFixtureLoaderTest` asserts version and minimum real fixture case counts instead of requiring empty fixtures.
- [ ] `RedirectPolicyContractFixtureTest` passes against `NetworkContractFixtures/redirect-policy.json`.
- [ ] Android non-followed redirect responses retain status and headers but expose an empty body.
- [ ] Focused `:mavio-network:test` runs for contract loader and redirect policy pass.

## Blocked by

None - can start immediately.
