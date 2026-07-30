# Split iOS password reset into verification and password steps

Status: complete
Labels: ios, authentication, networking
Priority: P1
Phase: OpenAPI 0.8.0 migration

## Goal

Synchronize the iOS SDK with Volobackend OpenAPI 0.8.0 and split password reset
into an explicit six-digit code verification page followed by a password-only
reset page.

## Confirmed behavior

- Add SDK support for `POST /emails/availability`,
  `GET /usernames/availability`, and `POST /users/password/reset/check`.
- Remove the obsolete registration `username` request fields documented out of
  OpenAPI 0.8.0. Shipping registration behavior remains unchanged.
- Only the reset-code check is connected to product UI in this issue.
- Reuse the registration verification page's layout, copy, six code boxes,
  resend countdown, and explicit `Verify` action. Never submit automatically
  after the sixth digit.
- A successful check navigates silently to the password page. Failure stays on
  the verification page and preserves the code and countdown.
- A code shorter than six digits is rejected locally with
  `Please enter the six-digit verification code.`.
- The password page title remains `Create a new password`; its subtitle is
  `Enter and confirm your new password below.`.
- Remove the code and resend controls from the password page. New Password starts
  at the former code row's vertical position.
- Back from the password page preserves email, code, and countdown, clears both
  password fields, and requires a fresh explicit check before returning.
- Resend success clears the code and restarts the 60-second countdown. Failure
  preserves the current code and countdown.
- If final reset rejects the code, return to verification, clear the code and
  both passwords, preserve the countdown, and require verification again.
- Prefer a nonblank backend `msg` for all feedback; use local copy only when
  `msg` is absent.
- Successful final reset clears sensitive state, returns to Login, and preserves
  the existing success feedback behavior.

## TDD seams

1. `MavioNetwork`: exact method, path, auth, body/query, empty response, retry,
   and sensitive-description contracts.
2. `AuthenticationFlowModel`: two-step navigation, validation, single-flight,
   cancellation/stale fencing, resend, back, and final-code rejection behavior.
3. SwiftUI/XCUI: page layout, input state, loading/disabled state, Toasts, and
   navigation.
4. Real-backend lifecycle support: OpenAPI 0.8.0 registration identity capture
   and password-reset check lifecycle.

## Phases

### Phase 1: SDK contract

- [x] RED: add exact-contract tests for all three new endpoints and removed
      registration username fields.
- [x] GREEN: add the minimum destinations, payloads, and endpoint factories.

### Phase 2: Reset state machine

- [x] RED: add model tests for verification success/failure, short code,
      duplicate submission, cancellation/stale completion, resend, back, and
      final reset rejection.
- [x] GREEN: introduce the minimum two-step destination and verification task.

### Phase 3: Two-page UI

- [x] RED/GREEN: reuse the verification input/layout and split the existing
      reset view without introducing a generalized form framework.
- [x] Update automation fixtures and XCUI coverage.

### Phase 4: Verification and review

- [x] Run focused SDK, model, UI-contract, and interaction tests.
- [x] Run independent Standards and Spec reviews; fix accepted findings.
- [x] Update API integration inventory.
- [x] Mark this issue complete after independent review.

## Acceptance criteria

- [x] All three OpenAPI 0.8.0 endpoints are represented and contract-tested in
      the SDK.
- [x] Password reset cannot reach the password page without a successful
      explicit reset-code check.
- [x] Page state, back, resend, errors, and final-code rejection match the
      confirmed behavior.
- [x] Registration requests no longer expose or encode obsolete username fields.
- [x] Focused tests, build checks, and `git diff --check` pass.

## Verification

- `swift test --package-path Packages/MavioNetwork`: 674 tests, 0 failures.
- Focused `AuthenticationFlowModelTests`, `AuthenticationViewTests`, and
  `AutomationAuthenticationFixtureTests`: passed.
- `RegistrationResetSmokeTests.testRegistersLogsOutResetsPasswordAndLogsIn`:
  passed on the selected iOS Simulator, including invalid and valid explicit
  reset-code checks.
- `swift test` in `Tools/MavioBackendSmoke`: 27 tests, 0 failures.
- `xcodebuild build -project Mavio.xcodeproj -scheme Mavio` against the selected
  iOS Simulator with signing disabled: `BUILD SUCCEEDED`.
- Accepted Standards and Spec review findings were fixed with focused regression
  tests; both independent re-reviews are clean.
