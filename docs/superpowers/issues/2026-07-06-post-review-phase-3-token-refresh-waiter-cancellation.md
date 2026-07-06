Status: complete
Label: complete

## What to build

Close the Android token refresh waiter cancellation window so a cancelled waiter cannot remain registered and allow commit.

## Acceptance criteria

- [x] A waiter cancelled after registration but before awaiting the result unregisters.
- [x] Commit does not begin when no live waiter observed the flight.
- [x] Existing close-and-drain commit behavior remains covered and passing.

## Verification

- Red test: `./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.canceling joined waiter before awaiting result unregisters it'`.
- Green test: `./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'`.

## Blocked by

None - can start immediately.
