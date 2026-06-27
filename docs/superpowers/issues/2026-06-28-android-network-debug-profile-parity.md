Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Align Android app glue default environment selection with the accepted iOS debug/release semantics while keeping `mavio-app-networking` JVM-first. The package should use a generated app network profile: release maps to production and debug maps to the testing API endpoint.

## Acceptance criteria

- [ ] `mavio-app-networking` generates a profile constant from Gradle property `mavio.appNetworkProfile`.
- [ ] Default profile is release/production.
- [ ] `-Pmavio.appNetworkProfile=debug` selects `http://testing.api.mavio.ai:9000` with `isDebug=true`.
- [ ] Explicit `production()` and `debugTesting()` factories remain available.
- [ ] `MavioAPIClient.shared` still requires explicit `configureShared(...)`.
- [ ] `docs/android-network-contract.md` documents generated profile semantics.
- [ ] Focused release/default and debug profile tests pass.

## Blocked by

None - can start immediately.
