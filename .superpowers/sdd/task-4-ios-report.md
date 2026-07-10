# Task 4 iOS Report

Status: DONE

## Scope

- Completed only the iOS app root and `Packages/MavioNetwork` work for Task 4.
- Did not inspect, modify, test, or commit Android.
- Did not implement the Task 5 server sign-out path.

## Implementation

- Added atomic `UserCore.retireSession()` capture, generation advance, token/user clear, and login-required transition.
- Made `beginAuthSessionCommit()` serialize transition ownership, retire the open epoch, clear app state, close only the old `CoordinatedAuthSession`, install a fresh per-epoch refresh scope, and reopen admission without closing the long-lived coordinator, refresh client, or managed session owner.
- Bound refresh callbacks, staged loads, commits, discards, failure cleanup, login commits, and terminal invalidation to the captured epoch and session generation.
- Kept ordinary token refresh within the same epoch while advancing only session generation.
- Shielded terminal cleanup in an internal Swift `Task`; the cleanup completes after self-cancellation while the initiating request still observes cancellation.
- Preserved completed low-level refresh commits across plain owner close during final token revalidation.

## Recovered Defects

- Fixed direct refresh loads that could recapture a newly opened epoch after starting in a retired epoch.
- Fixed terminal invalidation fallback so an explicitly bound wrong epoch cannot pass through the legacy generation-only gate path.
- Made active refresh-scope teardown assertions wait for observable caller cancellation instead of racing asynchronous waiter deregistration.
- Updated the production terminal-refresh contract to expect cancellation after epoch retirement while still asserting login-required state.

## Verification

- `swift test --filter TokenRefreshCoordinatorTests`: passed, 27 tests.
- `swift test --filter NetworkPipelineTests/testRetiredRequestLeasePreventsFailureGateSessionBindingConsumption`: passed, 1 test.
- `swift test`: passed, 542 tests, 0 failures.
- Focused Task 4 `NetworkWiringTests`: passed.
- `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' -only-testing:MavioTests/NetworkWiringTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`: passed, 145 tests, 0 failures.
- `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`: passed, 163 tests, 1 skipped, 0 failures.
- `git diff --check`: passed in both the nested package and iOS root.

## Commits

- Nested iOS core: `c9ca1b2` (`fix: reject retired iOS auth invalidation gates`).
- iOS root: the Task 4 root commit containing this report; exact SHA is recorded in the final handoff.

## Review Finding

- Important: actor reentrancy lets a stale login commit resume after a newer `beginAuthSessionCommit` and unconditionally clear the newer pending tuple. Revalidate/consume the exact tuple after the store suspension and add a deterministic overlap test.

## Review Resolution

- Added a deterministic overlap test that pauses an old `commitAuthSession` continuation after its successful `UserCore` update, completes a newer `beginAuthSessionCommit`, and then resumes the old continuation.
- `commitAuthSession` now consumes `pendingAuthSessionCommit` only when its generation and epoch still match the tuple captured before the store suspension.
- Preserved the old commit's successful result because its store write already linearized before the newer transition retired it; the newest login remains authorized to commit.
- Preserved public signatures and existing transition behavior. No sign-out, nested-core source, or Android changes were made.

## Follow-up TDD And Verification Evidence

- RED overlap: `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=53A7EADB-933B-439D-94E5-E2B24A3905CF' -only-testing:MavioTests/NetworkWiringTests/testSuspendedAuthSessionCommitDoesNotConsumeNewerPendingCommit -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO` failed at `XCTAssertTrue(newestDidCommit)`, proving the old continuation consumed the newer tuple.
- GREEN overlap: the same focused test passed, 1 test, 0 failures.
- Focused `NetworkWiringTests`: passed, 146 tests, 0 failures.
- Full iOS app scheme: passed, 164 tests passed, 1 skipped, 0 failures.
- Full nested `swift test`: the first run had one transient failure in unchanged `testClosingDuringCommitAuthorizationCallbackDiscardsLoadedResult`; that test then passed in isolation and the immediate full rerun passed, 542 tests, 0 failures.
- Independent read-only review: no Critical, Important, or Minor findings.
- `git diff --check`: passed; the nested package remained clean and unchanged.

## Follow-up SHAs

- Task 4 iOS root baseline: `8f0bad3b35c599a21895389380f19a769c97f6fb`.
- iOS overlap fix and regression test: `a21a1aa219370a139520956cb1b46114de88c5dd`.
- Nested iOS core remained unchanged at `c9ca1b205ea7b9abb6c933f2948a41be2312aacb`.
- The report-only evidence commit SHA is recorded in the final handoff.
## Final Review Finding

- Important: overlapping stale failure gate mutates participant/refresh/staging state before epoch-generation validation. Validate first, then recheck pending identity after suspension before joining.

## Final Review Resolution

- Added `testStaleFailureGateCannotJoinOverlappingPendingCleanup` with deterministic gates for the first cleanup and the stale gate validation.
- RED result: the stale continuation observed `refreshGeneration == 2` instead of `1` before rejection, proving the old path mutated cleanup state before consuming the wrong epoch-generation gate. The test also asserts active participants and staged-session state at that point.
- GREEN result: the same test completed successfully in `Test-Mavio-2026.07.11_00-43-58-+0800.xcresult`.
- Production fix validates the failure binding before joining, rechecks the captured `PendingRefreshFailureClear` after actor suspension, and only then advances refresh generation, clears staging, and adds a cleanup participant. Cleanup release, the internal cancellation shield, valid participants, public APIs, and the no-sign-out boundary remain unchanged.

## Verification Evidence

- `swiftc -parse Mavio/Networking/AppAuthSessionCoordinator.swift Mavio/Domain/UserCore.swift MavioTests/NetworkWiringTests.swift`: passed.
- Nested focused package tests: 27 passed.
- Nested full package tests: 542 executed; unrelated sandbox-dependent compile-probe failures prevented a clean full-package result in this host session.
- Fresh iOS app-scheme focused and full test commands were attempted with the Task 4 destination, but CoreSimulator had no available simulator device and SwiftPM cache paths outside the workspace were not writable. The existing focused GREEN result above remains the final regression evidence.
- `git diff --check`: passed.

## Final SHAs

- iOS root baseline: `f6dfaae`.
- Nested iOS core remained unchanged at `c9ca1b205ea7b9abb6c933f2948a41be2312aacb`.
- Final iOS root commit was blocked: `git add` could not create `.git/index.lock` because this workspace exposes `.git` as read-only. No commit SHA is claimed.
