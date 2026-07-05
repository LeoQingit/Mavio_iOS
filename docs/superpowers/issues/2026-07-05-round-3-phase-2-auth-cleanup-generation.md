# Round 3 Phase 2: Auth Cleanup Generation Guard

Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-3-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-3.md`

## What to build

Prevent refresh commits that were staged before auth cleanup from writing a stale token after cleanup has cleared session state, on both iOS and Android app auth coordinators.

## Acceptance criteria

- [x] iOS cleanup increments an internal refresh generation and makes previously staged refresh commits stale.
- [x] Android cleanup increments the same conceptual generation and makes previously staged refresh commits stale.
- [x] Existing successful refresh commit paths remain green.
- [x] Focused iOS and Android auth coordinator tests pass.
- [x] No public API changes.

## Completion notes

- Added deterministic iOS and Android regression coverage for a commit that has already consumed a staged refresh result, then pauses before writing while `handleRefreshFailure()` clears app auth state.
- Added internal staged-session generation guards on both app auth coordinators. Cleanup advances the generation before clearing staged entries; commit rejects the consumed entry if its generation no longer matches after the pre-write suspension point.
- Existing successful staged commit, stale commit, discard, and refresh failure coordinator paths remain green.

## Verification

RED:

- `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRejectsCommitThatRacesAfterRefreshFailureCleanup CODE_SIGNING_ALLOWED=NO` failed before the guard with `failed - Expected error` and `XCTAssertNil failed: "Token(token: "fresh", ...)"`
- `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest.refresh failure makes previously loaded commit stale'` failed before the guard because the expected `StaleRefreshCommit` was not produced.

GREEN:

- `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRejectsCommitThatRacesAfterRefreshFailureCleanup CODE_SIGNING_ALLOWED=NO`
- `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshesTokenWithUnknownExpiry -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorConcurrentAppRefreshCallersShareOneLoadedSession -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorAccessTokenCommitsLoadedTokenThroughRefreshPipeline -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorCommitsMatchingStagedRefreshIDsIndependently -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRejectsStaleRefreshCommitAfterExactEntryWasConsumed -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorDiscardAfterCommitIsNoOp -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRejectsNilRefreshIDCommit -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorDiscardMakesLoadedRefreshCommitStale -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRejectsCommitThatRacesAfterRefreshFailureCleanup -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorReuseRefreshFailureKeepsCurrentToken -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshFailureClearsStagedRefreshSessions -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshFailureCanClearSessionAndReturnToLogin CODE_SIGNING_ALLOWED=NO`
- `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest.refresh failure makes previously loaded commit stale'`
- `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest'`

## Blocked by

None - can start immediately.
