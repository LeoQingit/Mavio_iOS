Status: ready-for-agent

## What to build

Close the accepted findings from the latest multi-agent network review without changing previously accepted policy decisions.

Scope:
- Forward Android custom auth-session refresh-failure gates through borrowed wrappers.
- Keep iOS app XCTest runtime guards synchronized with the canonical required-test list.
- Harden Android CI validation for root `gradle.lockfile` drift and explicit strict Gradle probes.
- Add iOS coverage for the `503 -> 401 -> transient failure` retry boundary that the review docs already claim.

Out of scope:
- Gemini memory-backed upload hard caps remain an accepted risk.
- Cancellation-after-terminal-refresh-failure remains cancellation-winning by current parity policy.
- URL/host/path/baseURL input-defense deferrals remain untouched.

## Acceptance criteria

- [ ] Android custom auth sessions that implement gate-aware refresh-failure handling receive the original `TokenRefreshFailureReportGate` through `MavioAPIClient.Dependencies.production(authSession:)`.
- [ ] iOS unit and coverage xcresult guards require the same app `NetworkWiringTests` listed by `Scripts/validate-network-ci-config.rb`.
- [ ] Android CI validator fails on dirty root `gradle.lockfile`.
- [ ] Android standalone Gradle probes in the config validator use explicit `--dependency-verification strict`.
- [ ] iOS has a behavior test covering `503 -> 401 -> transient failure` boundedness.
- [ ] Targeted iOS and Android verification commands pass.

## Blocked by

None - can start immediately.
