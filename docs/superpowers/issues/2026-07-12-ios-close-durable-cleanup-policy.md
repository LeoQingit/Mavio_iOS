# Decide durable auth cleanup across iOS coordinator close

Status: complete

## What to build

Implement the selected hybrid policy: only cleanup already classified as terminal
unauthorized may retain authority across coordinator close. All other refresh-failure
cleanup loses durable write authority when close wins.

## Acceptance criteria

- [x] A deterministic close-between-check-and-write test proves admitted terminal
      unauthorized cleanup can still clear the same-generation session.
- [x] The same interleaving proves non-terminal cleanup cannot write after close.
- [x] Cancellation and replacement-generation safety remain intact.
- [x] The implementation reuses existing failure classification and generation fencing;
      it adds no public API or general-purpose auth state machine.

## Decision

Option C selected: terminal unauthorized cleanup wins; close wins for every other
cleanup category.

## Reopened P2 follow-up

- Protected-endpoint missing-token cleanup must still require login while the
  coordinator is open, but its locally-created gate is not terminal unauthorized
  authority and must not survive close.
- Terminal admission must not execute session-epoch transition callbacks while the
  lifecycle lock is held; reentrant cancellation may call `close()`.

## Implementation

- Terminal cleanup admission requires an already-claimed `TokenRefreshFailureReportGate`
  binding; direct and missing-token cleanup remain non-terminal.
- Caller audit confirmed that production forwards a non-nil gate to app cleanup only
  after terminal classification and report claim; native transient and other
  non-terminal failures exit before cleanup dispatch.
- Pending cleanup records terminal admission per session generation. `UserCore` checks
  non-terminal close authority at its write boundary and retains the existing generation
  compare for every write. Overlapping participants merge authority only for the same
  generation, so terminal admission cannot promote a replacement generation.
- Close and terminal gate consumption share the coordinator lifecycle lock, so close
  before admission neither consumes the gate nor grants durable cleanup authority.

## TDD evidence

- RED A: the terminal close-window regression exposed the old post-admission close guard,
  which left `expired-token` stored after close instead of requiring login.
- GREEN A: `testAdmittedTerminalInvalidationClearsSameGenerationAfterCoordinatorClose`
  passed in isolation.
- RED B: the first deliberately broad GREEN let non-terminal cleanup clear
  `current-token` and set login-required after close.
- GREEN B: `testAdmittedNonTerminalCleanupCannotWriteAfterCoordinatorClose` passed in
  isolation after terminal admission became the durability boundary.
- The final focused policy/safety gate passed `10/10` for caller cancellation,
  replacement generation, retired epoch, wrong epoch, and close before terminal
  admission. The additional admitted-terminal replacement-generation regression also
  passed in the same focused run.
- Full app scheme: `xcodebuild test -project Mavio.xcodeproj -scheme Mavio
  -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF'
  -parallel-testing-enabled NO` executed `190` tests, skipped the
  opt-in real-backend test, and failed `0`.
- After the final write-plan seam placement, the focused policy/overlap set,
  `NetworkWiringTests`, and the full `Mavio` scheme were rerun and exited `0`.
- The network gate's app XCTest phase passed `189/189` and its xcresult
  required-test assertions; the backend smoke-tool phase also passed.
- CI configuration gate was blocked before source validation because the sibling Android
  checkout is at `217130aa52d25e6845f482bf40c3e57ffcc8252e`, while
  `.github/network-ci/android-ref.txt` requires
  `d6bb3c75933b354d26ed42d75ce66a10358297f8`. Android state was not changed.
- `git diff --check`: passed.
- Recovery verification after the worker interruption reran the four Option C boundary
  tests against the final worktree: `4/4` passed and `xcodebuild` exited `0`.
- Reopened RED A: in an isolated snapshot, granting durable authority to the missing-token
  cleanup made `testMissingProtectedTokenCleanupCannotCrossCoordinatorClose` fail because
  close was followed by an incorrect login-required write.
- Reopened RED B: moving epoch retirement back inside lifecycle admission caused the
  reentrant-close test host to hang until the simulator terminated it with Mach `-308`
  (`xcodebuild` exit `65`). GREEN retires leases before taking the lifecycle lock, then
  atomically lets either close or claimed-gate consumption win.
- Full-class RED exposed a compatibility regression for a claimed generation-only gate
  joining an existing pending clear: `173/174` passed and the newer token remained stored.
  GREEN removes only the redundant exact-epoch precheck in the already-pending branch;
  lifecycle-locked claimed consumption remains the admission boundary.
- Final focused policy/overlap run passed `8/8`; full `NetworkWiringTests` passed `174/174`.
- Final app scheme passed `193` tests with `0` failures; the single real-backend lifecycle
  test was skipped by its explicit opt-in guard.
- Independent read-only review found no actionable P1/P2 issue in durable admission,
  close linearization, same-generation authority merging, replacement fencing, or cleanup
  completion. Final `git diff --check` passed.
- Fresh reviewer-validation RED/GREEN confirmed both reopened findings: bound-only
  admission cleared the session across close, non-terminal missing-token authority set
  login-required after close, and moving epoch retirement under the lifecycle lock caused
  the test host to be killed before completion. Restoring claimed admission, the
  non-terminal write fence, and outside-lock retirement made each regression pass.
- The final seven-test Option C gate passed `7/7`; full `NetworkWiringTests` passed
  `174/174` with `xcodebuild` exit `0`.

## Files

- `Mavio/Domain/UserCore.swift`
- `Mavio/Networking/AppAuthSessionCoordinator.swift`
- `MavioTests/NetworkWiringTests.swift`
- `docs/superpowers/issues/2026-07-12-ios-close-durable-cleanup-policy.md`
