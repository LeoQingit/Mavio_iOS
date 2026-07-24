# Add a repeatable real-backend 401 physical-device checkpoint

Status: complete
Labels: test-automation, ios, real-backend
Priority: P1
Phase: P1 physical follow-up
Parent: `docs/network-real-backend-test-plan.md`

## Goal

Prove on Leo's iPhone that a real testing-backend 401 drives the app to
`loginRequired`, presents the expiry state, and permits real re-login recovery.

## Scope

- Run only on the explicitly selected Leo iPhone; do not use nino.
- Use the approved fixed verification-code opt-in without copying the code into
  command lines or retained artifacts.
- Keep the checkpoint to one app-hosted real-backend test so repeated disposable
  registrations do not amplify testing-backend rate pressure.
- Preserve structured `.xcresult` and reject skipped, failed, or missing evidence.
- Record the forced IV-1..5 matrix separately when backend 422 prevents a clean run.

## TDD slices

1. RED: the runner contract test failed because no physical-device 401 runner existed.
2. GREEN: add signed `build-for-testing`, temporary `.xctestrun` environment injection,
   exact test selection, and structured-result validation.
3. RED/GREEN: add result-verifier behavior tests for failed suite, skipped test, and
   missing required test.
4. Execute once on Leo's connected, unlocked iPhone and independently review the result.

## Verification

- `ruby Scripts/run-real-backend-401-device-tests.rb`: PASS.
- `ruby Scripts/verify-real-backend-401-device-result-tests.rb`: PASS.
- `bash -n Scripts/run-real-backend-401-device-test.sh`: PASS.
- Leo's iPhone 15 Pro Max / iOS 26.5.2 canonical run:
  1 passed, 0 skipped, 0 failed, 3.587 seconds.
- Result:
  `/tmp/mavio-401-real-device-leo-20260724/canonical-runner/RealBackend401Device-20260724-104218.xcresult`.

## Coverage boundary

The passing method is
`RealBackendSessionUITests/testBackendInvalidationReturnsToLoginAndAuthenticationFlowRecovers`.
It covers UI-4/5/6 through the app-hosted SwiftUI state/model wiring and real backend,
not through `XCUIApplication`.

The full `RealBackendForcedLogoutReloginTests` physical matrix is not green. One run
reached IV-4 recovery registration and then received backend 422; an isolated repeat
received 422 during initial registration. This is retained as a real testing-backend
data/rate-pressure limitation and is not reported as an App 401 failure.

## Acceptance criteria

- [x] Explicit Leo device selection is required.
- [x] Real backend 401 → `loginRequired`/expiry toast → re-login passes on device.
- [x] Logout/re-login and delete-account cleanup pass in the same checkpoint.
- [x] Missing, skipped, or failed structured results cannot pass.
- [x] Full IV matrix partial failure is documented without inflating coverage.
