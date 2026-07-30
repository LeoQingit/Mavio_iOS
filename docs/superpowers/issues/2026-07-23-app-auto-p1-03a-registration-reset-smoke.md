# Cover deterministic registration and password-reset smoke

Status: complete
Labels: test-automation, ios, auth, registration, password-reset, xcuittest
Priority: P1
Phase: P1
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p1-03-login-home-profile-smoke.md`

## Goal

Complete the local deterministic E2E-02 journey through the real Sign up,
VerificationCode, forgot-password, and reset-password UI.

## Scope

- Add only the DEBUG-only local adapter needed by this journey; do not use public
  internet or a live backend.
- Register through the public UI with fixed verification code `037941`, reach Home,
  then log out.
- Reset the registered account's password through the forgot-password UI and prove
  the new password can log in.
- Keep stable accessibility identifiers independent of localized copy.
- Treat `037941` and the synthetic invalid code `000000` as user-authorized public
  fixtures: both may appear in test source and XCTest's generated input trace. Never
  use or record a real OTP, real password, or real account secret, and keep all local
  fixture markers out of Release.

## TDD slices

1. Submit a registration request, enter `037941`, and reach Home. **Complete:**
   `local-registration` starts from an empty in-process account, drives the real
   Sign up / verification / success UI, and reaches Home.
2. Log out through the public UI. **Complete:** after registration the same
   in-process journey switches to Profile, taps the real logout action, and returns to
   the authentication landing screen.
3. Start forgot password, enter `037941`, set a new password, and log in with it.
   **Complete:** the same in-process account replaces its stored password hash only
   after the matching reset email and fixed code, rejects the old hash, accepts the
   new hash, and the public UI returns to Login before reaching Home.
4. Enter one incorrect verification code, observe a recoverable error, then complete
   the same flow with `037941` without relaunching. **Complete:** the local actor
   preserves the pending reset and current password after the incorrect code, and the
   same Reset screen recovers through public keyboard input before reaching Home.

## Slice 1 checkpoint

- The DEBUG-only `local-registration` scenario requires `--automation-reset-data`.
  Missing reset, unknown/duplicate automation arguments, and debug-fixture conflicts
  remain fail-closed without persistent-state mutation.
- Registration reuses the automation Keychain and restore-suppression services, one
  `UserCore`, one `AppAuthSessionCoordinator`, the isolated automation analysis store,
  and the existing `ContentView` graph. `MavioApp` owns the in-process account actor so
  SwiftUI reconstruction cannot split session loading from the authentication adapter.
- The minimal account actor records only a pending registration email. The adapter
  creates a local user only when `emailRegister` supplies that same email and the fixed
  code `037941`, then returns the automation JWT through the existing begin/commit
  session path. Password reset and unsupported operations remain deferred.
- Stable leaf/control identifiers cover Sign up, verification, and success. The UI
  test enters username, email, password, and the fixed code through real controls,
  continues from success, and observes `mavio.home.main.screen`; credentials are not
  launch arguments, password entry remains `<redacted>` in XCTest output, and the test
  keeps only the standard failure screenshot/hierarchy without custom sensitive-input
  logging.
- TDD RED first failed to compile because the launch scenario/account state did not
  exist. The first UI GREEN attempt then failed because the software keyboard obscured
  the submit button; sending Return through the secure field made the public button
  hittable without coordinates or a fixed delay.
- Focused verification passed 21/21 launch/fixture/composition tests and the
  registration UI test at 1/1. Serial regression passed RegistrationResetSmoke,
  AuthenticationSmoke, and LoggedOutLaunch together at 3/3 with 0 failures. The
  Release simulator build passed, and its app binary contains none of the local
  scenario, fixed code, registration account ID, or registration email fixture
  markers.

## Slice 1 review remediation

- **Closed — fixture graph lifetime (P1).** One
  `AutomationAuthenticationComposition` now owns the session state, `UserCore`,
  analysis store, and authentication network, and the fixture view retains only that
  composition as a `@StateObject`. A behavior test proves its network coordinator
  commits into the composition-owned `UserCore`; all three UI journeys passed again
  after the change.
- **Closed by explicit fixture policy — failure evidence (P2).** `037941` and the
  `.invalid` fixture email are public test values. Password input remains `<redacted>`;
  real OTPs, passwords, and account secrets are prohibited. Standard failure
  screenshot/hierarchy evidence remains enabled.
- The independent re-review reported no remaining P0, P1, or P2 finding. Its two
  non-blocking P3 notes were also resolved by aligning the evidence wording and
  replacing the tautological identity assertion with the coordinator/UserCore
  behavior test.

## Slice 2 checkpoint

- `RegistrationResetSmokeTests` now continues from Home through the existing
  `mavio.tab.main.profile` Button, observes `mavio.profile.main.screen`, taps the
  unique `mavio.profile.main.logout` Button, and waits for
  `mavio.auth.landing.screen`.
- The Profile tab and logout identifiers each resolve to exactly one Button and zero
  StaticText elements. The journey uses no localized copy, coordinates, fixed delay,
  termination, or relaunch.
- No production code, fixture state, password-reset behavior, or incorrect-code path
  was added. The registered in-memory account remains available to the next slice
  until the next reset launch.
- The existing public logout seam was already complete, so this slice was GREEN on
  its first focused run; no synthetic RED is claimed.
- Focused RegistrationResetSmoke passed 1/1. The existing account lifecycle logout
  test passed 1/1. Serial regression passed RegistrationResetSmoke,
  AuthenticationSmoke, and LoggedOutLaunch at 3/3 with 0 failures in 82.356 seconds.

## Slice 3 checkpoint

- The DEBUG-only account actor now records a pending reset only for the registered
  email. `resetPassword` requires that email and `037941`, replaces the stored
  password hash, and clears the pending reset. Email/password sign-in compares the
  current email and hash, returning HTTP 401 for the old hash and the local
  automation JWT for the new hash.
- The network adapter delegates request-code, password-reset, and email/password
  sign-in to the same composition-owned actor. No public network, relaunch, launch
  argument credential, or Release fixture path was added.
- Stable identifiers now cover Forgot Password and Reset Password screens, fields,
  and submit actions. Reusable login/code input views accept identifiers while
  preserving the existing registration identifiers.
- `RegistrationResetSmokeTests` continues in the same process after logout, requests
  a reset for the registered email, enters `037941`, submits matching secure password
  fields, returns to Login, and proves the new password reaches Home. Password input
  remains `<redacted>` in XCTest output; assertions use identifiers rather than
  localized copy.
- TDD RED first failed because the fixture did not support reset-password state or
  password login. The actor test then passed after the minimal state transition was
  implemented. The first UI run exposed an iOS system strong-password panel while
  moving from the numeric verification-code keyboard to the first secure field.
  The test now closes that panel through its public `xmark` accessibility identifier
  and waits for the public lowercase `a` keyboard key before entering the password;
  it uses no coordinate or fixed delay.
- Focused RegistrationResetSmoke passed 1/1. Automation launch/config, fixture, and
  AuthenticationFlowModel tests passed 71/71. Serial regression passed
  RegistrationResetSmoke, AuthenticationSmoke, and LoggedOutLaunch at 3/3 with
  0 failures in 118.273 seconds.

## Slice 3 review remediation

- **Closed — reusable verification-input source assertion (P1).** The independent
  review found that an existing `AuthenticationViewTests` assertion still matched
  the old single-line `VerificationCodeInput(code:)` spelling. The new multiline
  call with an identifier made the complete App test target deterministically fail
  even though the focused 71 tests were green.
- The focused assertion test reproduced RED, then was updated to verify the
  registration/reset flow binding and each stable code-field identifier separately.
  It passed 1/1 after the fix, and the complete `AuthenticationViewTests` class
  passed 9/9. No product behavior changed.

## Slice 4 checkpoint

- An incorrect six-digit reset code now returns the same standard error shape used by
  the production flow: `NetworkError.backend` with code
  `InvalidVerificationCode`, no detail, an empty backend message, HTTP 400, and an
  empty retained body. `AuthenticationSupport` was not changed.
- The actor rejects the incorrect code without clearing the pending reset or changing
  the current password hash. The old password still authenticates until the same
  pending reset receives `037941`; that successful request replaces the hash and
  consumes the pending reset. A second replacement is rejected, and its password hash
  never becomes valid.
- The UI journey first submits `000000`, waits for exactly one
  `mavio.toast.message`, proves `mavio.auth.reset.screen` remains visible and Login is
  absent, then clears all six digits with `XCUIKeyboardKey.delete`. It enters
  `037941`, submits the still-populated secure password fields, returns to Login, and
  reaches Home with the new password in the same process.
- The journey does not assert localized Toast copy and uses no relaunch, coordinate,
  fixed delay, private state, or adapter counter. The existing public `xmark` and
  lowercase `a` keyboard synchronization remains the only handling required for the
  system strong-password panel.
- TDD RED reproduced the previous `unsupportedOperation` error for the incorrect
  code. The focused actor test passed after the minimal error/state transition.
  Actor/flow/view/config tests passed 81/81; focused RegistrationResetSmoke passed
  1/1; and serial RegistrationResetSmoke, AuthenticationSmoke, and LoggedOutLaunch
  passed 3/3 with 0 failures in 120.517 seconds.
- The complete `MavioTests` target passed 1,359 tests with 5 expected skips and
  0 failures. The Release simulator build passed, and its executable contains none of
  the local-registration scenario, fixed code, local account actor, registration
  email, or local session markers.

## Final review

- **Spec Review: PASS.** The independent reviewer reported no P0–P3 findings across
  the error contract, preserved reset state, one-time password replacement, in-place
  UI recovery, identifier wiring, scope boundary, and recorded verification.
- **Standards/Test-Trustworthiness Review: PASS.** The initial review found one P3
  documentation mismatch because `000000` appears in the public XCTest input trace.
  Scope and acceptance now explicitly classify `037941` and synthetic invalid code
  `000000` as public fixtures while continuing to prohibit real OTPs, real passwords,
  and real account secrets. The same reviewer confirmed the P3 closed with no
  remaining finding.
- Final evidence remains: actor/flow/view/config 81/81; focused
  RegistrationResetSmoke 1/1; serial RegistrationResetSmoke, AuthenticationSmoke,
  and LoggedOutLaunch 3/3; complete `MavioTests` 1,359 passed plus 5 expected skips;
  Release simulator build and fixture-marker inspection PASS; ticket diff check PASS.

## Verification

Run each focused slice, the complete local E2E-02 smoke, existing interaction UI
tests, and `MavioTests`.

## Acceptance criteria

- Local E2E-02 passes through the real App UI without public internet.
- Registration and password reset both use the DEBUG-only adapter and fixed code
  `037941`.
- One incorrect-code attempt recovers in place.
- Stable identifiers drive all critical actions. The public fixtures `037941` and
  synthetic invalid code `000000` may appear in XCTest's generated trace; real OTPs,
  real passwords, and real account secrets do not.
- Test account and session state are isolated and cleaned up after the journey.

## Review focus

Review production-graph isolation, real UI coverage, password replacement semantics,
recoverability, identifier stability, sensitive-value handling, and assertion quality.
