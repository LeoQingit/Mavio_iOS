# Cover deterministic login, relaunch, Home, and Profile smoke

Status: complete
Labels: test-automation, ios, auth, session, home, profile, xcuittest
Priority: P1
Phase: P1
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p1-02-logged-out-launch.md`

## Goal

Complete the local deterministic E2E-01 journey through public UI behavior.

## Scope

- Add only the deterministic auth/session adapter needed by this slice.
- Log in, reach Home, switch to Profile, and observe the fixture account.
- Terminate/relaunch and prove session restoration; log out and prove credential cleanup.
- Cover one recoverable wrong-password or offline state without real network access.

## TDD slices

1. Login success reaches Home. **Complete:** the isolated local fixture account travels through the real `LoginView` / `AuthenticationFlowModel` / `ContentView` route and reaches `HomeView`.
2. Profile exposes the current account through stable identifiers. **Complete:** the
   real main tab switches to Profile and exposes the fixture username.
3. Relaunch restores the same session. **Complete:** `local-auth` may relaunch without
   reset, preserving its automation Keychain credential and restore-suppression state;
   the UI journey terminates after login and returns directly to Home.
4. Logout and relaunch return to auth. **Complete:** the restored session exits through
   the real Profile logout button, reaches the auth landing screen, and remains logged
   out after a no-reset relaunch.
5. One representative failure recovers without duplicate submission. **Complete:**
   an unauthorized local sign-in stays on Login, exposes one stable warning toast,
   clears the secure field, and accepts the fixed account on the next submission.

## Slice 1 checkpoint

- DEBUG-only `local-auth` launch composition uses an automation-only Keychain credential
  service and restore-suppression service.
- One `UserCore` instance is shared by the local `AppAuthSessionCoordinator`,
  `AppSessionViewState`, `MainTabRuntime`, and `AnalysisSessionCoordinator`.
- The local adapter accepts only `automation.user@example.invalid` plus the expected
  password hash, commits a durable fixture JWT through the real begin/commit path,
  serves a local `UserView`, and keeps account/notice operations off the public network.
- Stable identifiers cover the Login screen, email, password, submit control, and the
  page-level Home container (`mavio.home.main.screen`); `.contain` preserves future
  child identifiers.
- The UI test keeps the password out of launch arguments and emits no custom attachments.
- Focused verification on iPhone 17 simulator
  `6B868684-350A-4714-A9BA-B0528C4D0025`: 12 unit/configuration tests and the
  Login-to-Home UI test pass; the existing logged-out relaunch UI test also passes.
- Reviewer remediation RED/GREEN: the UI assertion failed with the old Home identifier,
  then passed after moving the plan-conformant identifier to the page container.
- Logout and representative failure recovery remain intentionally out of this slice.

## Slice 2 checkpoint

- The Profile tab is reached through `mavio.tab.main.profile`; the Home tab also exposes
  the symmetric `mavio.tab.main.home` identifier.
- Profile uses the page-level `mavio.profile.main.screen` contain container and exposes
  `mavio.profile.main.username` without relying on localized page copy.
- The UI journey observes the fixture presentation username `@Automation User`.
- TDD RED failed at the missing Profile tab identifier. Focused GREEN then exercised
  Login → Home → Profile and the fixture username on iPhone 17 simulator
  `6B868684-350A-4714-A9BA-B0528C4D0025`.
- Regression verification ran the extended authentication journey and the existing
  logged-out relaunch test together: 2 tests, 0 failures.

## Slice 3 checkpoint

- `local-auth` without `--automation-reset-data` is valid and does not delete its
  credential or clear restore suppression; `logged-out` still requires reset.
- Unknown, duplicate, unsupported, and conflicting automation arguments remain
  fail-closed without mutating persistent account state.
- The existing UI journey logs in after a reset, observes Home and Profile, terminates
  the app, then relaunches `local-auth` without reset and waits directly for
  `mavio.home.main.screen`. It performs no second login action, fixed delay, or public
  network request.
- TDD RED was recorded by the new configuration test for no-reset `local-auth`; focused
  GREEN passed all 12 configuration tests. The UI acceptance was GREEN on its first run
  after that unit-driven implementation, so no synthetic UI RED is claimed.
- Serial regression on iPhone 17 simulator
  `6B868684-350A-4714-A9BA-B0528C4D0025` passed 12/12 configuration tests, followed by
  AuthenticationSmoke and LoggedOutLaunch together at 2/2 tests with 0 failures.

## Slice 4 checkpoint

- The logout Button exposes `mavio.profile.main.logout`, so the public UI query remains
  unique and clickable without English copy or coordinates.
- After authenticated no-reset restoration, the journey switches to Profile, taps the
  real logout action, waits for `mavio.auth.landing.screen`, terminates, and launches
  again with the same no-reset `local-auth` arguments. The second landing assertion
  proves credential retirement persisted across process restart.
- No logout product behavior, fixed delay, public network dependency, or test abstraction
  was added.
- TDD RED failed because the real logout Button had no stable identifier. The first
  GREEN attempt attached the identifier to its label and exposed SwiftUI propagation to
  both Button and StaticText; later reviewer remediation moved it to the Button itself.
- Focused
  `AccountLifecycleTests.testLogoutRetiresLocallyStopsAccountStateAndReturnsBeforeRemoteCompletion`
  passed, confirming the existing local credential-retirement behavior remains intact.
- Serial regression on iPhone 17 simulator
  `6B868684-350A-4714-A9BA-B0528C4D0025` passed AuthenticationSmoke and
  LoggedOutLaunch together at 2/2 tests with 0 failures.

## Slice 5 checkpoint

- A non-fixture credential now fails through the same public network error seam as a
  backend response: `NetworkError.httpStatus` with status 401 and an empty bounded body.
  The fixture still rejects unsupported account operations.
- The UI journey first submits the nonsensitive wrong password `WrongLocalSmoke1!`,
  waits for exactly one `mavio.toast.message` StaticText without asserting localized
  copy, confirms the Login screen remains visible, and then types the fixed password
  into the already-cleared secure field. The existing Home, Profile, relaunch, logout,
  and logged-out relaunch journey continues unchanged.
- The toast identifier is attached only to the `Text` leaf. A `.contain` boundary on
  `ContentView` prevents its page-state identifier from overwriting descendant IDs.
  Preserving those descendants exposed the earlier label-attached Profile identifier
  on both Button and StaticText; reviewer remediation later moved it to the Button.
- Adapter TDD RED first observed the old fixture-specific error and GREEN passed after
  returning HTTP 401. UI RED then observed a visible toast with no stable toast ID.
  Intermediate reruns isolated deterministic accessibility propagation symptoms; the
  final focused AuthenticationSmoke passed 1/1 with no evidence of a flake.
- Focused verification passed 16/16 tests: two fixture tests, twelve launch
  configuration tests, and two authentication failure mapping/model tests. Serial UI
  regression passed AuthenticationSmoke and LoggedOutLaunch together at 2/2 tests
  with 0 failures on iPhone 17 simulator
  `6B868684-350A-4714-A9BA-B0528C4D0025`.
- No password launch argument, fixed delay, public network dependency, adapter counter,
  test-only product abstraction, or authentication behavior change was added.

## Independent review remediation

- **Closed — automation analysis storage isolation (P2).** `local-auth` now uses
  `Application Support/Mavio/Automation/AnalysisSessions`. A reset launch synchronously
  removes only this root before fixture view construction; a no-reset relaunch preserves
  it. The injected reset seam proves one reset call, no call without the flag, and
  fail-closed launch on deletion error. The same store instance travels through
  `ContentView`, `MainTabView`, and `MainTabRuntime` into `AnalysisSessionCoordinator`;
  the production `Mavio/AnalysisSessions` root is unchanged. The fixture supplies the
  same injected `FileManager` to root resolution and store operations; the follow-up
  fixture-focused run passed 4/4.
- **Closed — RecordingFlow account composition (P2).** The production initializer
  accepts `UserCore = .shared`, all three identity providers capture that instance, and
  `MainTabRuntime` supplies its injected core. The retained behavior test starts a Home
  recording with an isolated core and observes its identity on the camera route. A
  temporary source-shape assertion used during RED diagnosis was removed rather than
  making implementation text a contract.
- **Closed — UI failure evidence (P2).** `AuthenticationSmokeTests` now matches the
  logged-out suite's lifecycle: it stops after the first failure and preserves a
  screenshot plus accessibility hierarchy only when the test fails. The ID uniqueness
  RED exercised this path and produced both attachments; credentials remain redacted in
  XCTest input logging and are not added as custom attachments.
- **Closed — control identifier uniqueness (P3).** Home/Profile tab and logout IDs moved
  from their `Text` labels to the actionable `Button` elements. The UI journey asserts
  each ID resolves to exactly one Button and zero StaticText elements. RED observed one
  Home StaticText match; GREEN completed the full authentication journey.
- Final remediation verification passed 21/21 focused tests: four fixture tests,
  thirteen launch configuration tests, two RecordingFlow tests, and two recording
  integration identity/race tests. AuthenticationSmoke and LoggedOutLaunch passed
  serially at 2/2 with 0 failures. The Release simulator build also succeeded; the
  focused unit and UI runs compiled and exercised the Debug configuration.

## Final independent review

- **Spec review: PASS.** No P0, P1, P2, or P3 findings remain.
- **Standards review: PASS.** No P0, P1, P2, or P3 findings remain.
- Independent evidence reran 18/18 focused unit tests and 2/2 serial UI tests with
  0 failures; the UI run completed in 53.502 seconds.
- The reviewer confirmed the Release build boundary and found no remaining blocker for
  this ticket.

## Post-review full regression

- The complete `MavioTests` suite passed 1,358 tests with 5 expected skips and
  0 failures in 56.661 seconds.
- The complete `MavioInteractionUITests` suite passed 10/10 tests with 0 failures in
  102.570 seconds: AuthenticationSmoke, LoggedOut, and all 8 InteractiveSwipeBack
  tests.

## Verification

- Implementation/remediation verification: 21/21 focused tests, 2/2 serial UI tests,
  and the Release simulator build passed.
- Final independent review verification: 18/18 focused unit tests and 2/2 serial UI
  tests passed; both Spec and Standards reviews reported no P0-P3 findings.
- Post-review full regression: `MavioTests` passed 1,358 tests with 5 expected skips
  and 0 failures; `MavioInteractionUITests` passed 10/10 with 0 failures.

## Acceptance criteria

- [x] E2E-01 local journey passes without public internet or a live account.
- [x] Home/Profile/Tab identifiers do not depend on localized copy.
- [x] Scenario storage is isolated and no account/session state leaks across tests.

## Review focus

Review production-graph isolation, relaunch semantics, account leakage, and assertion quality.
