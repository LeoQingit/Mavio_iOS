# Connect registration referral-code redemption

Status: complete
Labels: ios, authentication, credits
Priority: P1
Phase: Registration completion

## Goal

Connect the existing `Enter your code` modal on `SignUpSuccessView` to
`POST /users/me/invite/redeem` without adding referral entry points to Login,
Profile, or other screens.

## Confirmed behavior

- Trim surrounding whitespace and uppercase the code before submission.
- Empty input does not reach the backend and shows
  `Please enter a referral code.`.
- Show a loading indicator and disable Verify while a request is in flight.
- Keep Close available; closing the modal or leaving the success page cancels the
  request and suppresses stale completion feedback.
- Prefer a nonblank backend `msg` for failure copy, except 401 authentication
  invalidation, which remains owned by the session-expired route.
- Without backend `msg`, use:
  - business rejection: `Invalid referral code.`
  - offline: `You appear to be offline. Please try again.`
  - unknown/transient failure: `Something went wrong. Please try again.`
- Authentication invalidation continues through the existing session-expired route.
- Failure keeps the modal open.
- Success publishes the returned `UserView`, closes the modal, shows
  `Referral code redeemed successfully.`, and hides the referral entry point for
  the remainder of the registration-success page.

## TDD seams

1. `AuthenticationFlowModel`: normalization, validation, submission state,
   cancellation, stale-result fencing, Toast behavior, and redeemed state.
2. `AppSessionViewState`: generation-fenced publication of the returned `UserView`.
3. `SignUpSuccessView`: modal binding, Verify state, success dismissal, and hiding
   the referral entry point.

Endpoint method/path/body coverage remains owned by `MavioBackendAPITests`.

## Phases

### Phase 1: Referral redemption state machine

- [x] RED: add model tests for empty, success, backend-msg failure, fallback
      failure, duplicate submit, close cancellation, and stale completion.
- [x] GREEN: add the smallest live adapter and `AuthenticationFlowModel` behavior.

### Phase 2: Current-session snapshot publication

- [x] RED: prove current-generation `UserView` publication and stale-session
      rejection through `AppSessionViewState`.
- [x] GREEN: publish the redeem response through the existing `UserCore` snapshot
      authority without introducing another repository.

### Phase 3: UI wiring and review

- [x] RED/GREEN: bind the existing modal and button to the model behavior; preserve
      the approved layout.
- [x] Run focused model, session-state, UI-contract, and network endpoint tests.
- [x] Run an independent subagent review and fix all accepted findings.
- [x] Update the API integration inventory to record this production context.

## Acceptance criteria

- [x] The existing registration-success Verify button sends the normalized code
      through `MavioUserAPI.redeemInvite`.
- [x] Success closes the modal, publishes the returned user, shows the confirmed
      success Toast, and prevents another redemption attempt on this page.
- [x] Failure copy follows the confirmed backend-`msg` policy and keeps the modal
      open.
- [x] Empty, duplicate, cancelled, and stale actions cannot mutate account/UI state.
- [x] No new referral entry point or generalized account repository is added.
- [x] All focused tests and `git diff --check` pass.
