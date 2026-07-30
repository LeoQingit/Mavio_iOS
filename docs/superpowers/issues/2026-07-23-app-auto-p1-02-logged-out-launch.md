# Cover logged-out cold launch through black-box UI

Status: complete
Labels: test-automation, ios, auth, accessibility, xcuittest
Priority: P1
Phase: P1
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p1-01-automation-launch-contract.md`

## Goal

Use `XCUIApplication` to prove a reset cold launch reaches the real logged-out App UI.

## Scope

- Add stable `mavio.auth...` identifiers to the auth landing screen and critical actions.
- Add a focused test in the existing `MavioInteractionUITests` target.
- Observe the real session bootstrap; do not host a login-only fixture.
- Attach screenshot/hierarchy on failure and synchronize on observable state, not sleep.

## TDD slices

1. Add the black-box test and observe RED because the launch contract/identifiers are absent.
2. Add one identifier/observable behavior at a time until GREEN.
3. Terminate/relaunch and prove the logged-out result remains stable.

## Verification

Run only the new logged-out suite, then existing interaction UI tests and `MavioTests`.

## Acceptance criteria

- The test imports XCTest only and locates elements by stable identifier.
- Loading disappears and sign-up/login/Apple actions exist and are hittable.
- No coordinates, English copy, private state, or fixed sleeps are the primary seam.

## Review focus

Review identifier stability, actual bootstrap coverage, synchronization, and evidence.

## Implementation record

Implemented on 2026-07-23:

- added stable identifiers for the logged-out landing screen and its sign-up,
  log-in, and Apple actions;
- added a black-box `XCUIApplication` test that uses the P1-01 logged-out reset
  launch contract, waits for observable accessibility state, and verifies the
  loading state is gone;
- terminates and relaunches the App in the same test to prove the logged-out
  result remains stable;
- attaches a screenshot and accessibility hierarchy with `keepAlways` only
  when the test fails.

TDD evidence on simulator `6B868684-350A-4714-A9BA-B0528C4D0025`:

- first RED: the landing screen identifier did not exist;
- subsequent RED slices failed in order on the absent sign-up, log-in, and
  Apple identifiers;
- GREEN: `LoggedOutLaunchTests` passed, 1 test with 0 failures;
- UI regression: `InteractiveSwipeBackTests` passed, 8 tests with 0 failures;
- App unit regression: `MavioTests` passed, 1,348 tests with 5 expected skips
  and 0 failures.

Verification uses normal local simulator signing because the automation reset
exercises the App's Keychain-backed credential store.

Files:

- `Mavio/App/LoginRegistrationView.swift`
- `MavioInteractionUITests/LoggedOutLaunchTests.swift`

## Review record

Independent Spec review: PASS, with no P0-P3 findings.

- confirmed the test exercises the real P1-01 reset/bootstrap path and checks
  the complete logged-out acceptance surface;
- independently repeated the focused logged-out test twice on the fixed
  simulator, with 2/2 runs passing.

Independent Standards review: PASS, with no P0-P3 findings.

- confirmed stable accessibility seams, observable-state synchronization, and
  failure-only evidence attachments;
- independently ran the focused logged-out test plus
  `InteractiveSwipeBackTests`, with 9 tests and 0 failures.
