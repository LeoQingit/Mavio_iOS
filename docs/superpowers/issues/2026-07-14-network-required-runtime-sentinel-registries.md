# Required runtime sentinel registries

Status: complete
Priority: P2

## What to build

Make the existing fail-closed required-test gates explicitly retain the smallest independent auth and transport publication sentinels on iOS and Android, and keep every validator/smoke-test mirror synchronized.

## Acceptance criteria

- [ ] iOS app unit, coverage, and Ruby validator registries include the four missing-token admission/publication boundary tests.
- [ ] iOS package unit and Ruby validator registries include the two central managed-session collector publication tests.
- [ ] Android core required-test map and Gradle smoke mirror include the four OkHttp publication tests.
- [ ] Android app Gradle smoke mirror includes the four auth tests already present in the required-test map.
- [ ] Exact-name absence, rename, skip, or failure remains fail-closed.
- [ ] iOS script syntax/validator and Android required-test tasks pass.

## Exact sentinels

### iOS app

- `testMissingProtectedTokenNewerLoginNoOpDoesNotPublishAuthoritativeFailure()`
- `testMissingProtectedTokenPublicationWaitsForOverlappingClearAggregate()`
- `testAppAuthSessionCoordinatorCancellationInMissingTokenAdmissionSnapshotWindowDoesNotRequireLogin()`
- `testAppAuthSessionCoordinatorCancellationAfterMissingProtectedTokenCleanupAdmissionRequiresLogin()`

### iOS package

- `ManagedSessionCollectorPublicationTests/testCollectorDeliversFirstTerminalResultThatArrivesBeforeContinuationPublication`
- `ManagedSessionCollectorPublicationTests/testCallerCancellationAfterPublicationPreventsTaskStart`

### Android core

- `successful publication fatal dispatch is attempted once while suspended()`
- `failed publication fatal dispatch is attempted once while suspended()`
- `completeResume dispatcher failure retries publication instead of hanging caller()`
- `failed request completeResume dispatcher rejection retries publication instead of hanging caller()`

### Android app smoke mirror

- `current token auth context cancellation after missing token cleanup admission completes login required()`
- `missing token failure waits for aggregate cleanup finalization()`
- `missing token cleanup failure waits for overlapping aggregate finalization()`
- `missing token generation no op does not publish authoritative failure()`

## Blocked by

None - can start immediately.

## Resolution

- Synchronized all four iOS app sentinels across unit, coverage, and Ruby mirrors.
- Synchronized both iOS package publication sentinels across unit and Ruby mirrors.
- Added the four OkHttp publication sentinels to the Android required map and smoke mirror.
- Updated the Android app smoke mirror for four tests already present in the required map.

## Verification

- iOS shell and Ruby syntax checks passed; Task 5 validator assertions passed before the expected dirty-tree guard.
- Android network/app smoke tests and required-test tasks passed.
- The plain Ruby validator remains blocked by the pre-existing Android checkout pin mismatch.
- Independent task review found no issues.
