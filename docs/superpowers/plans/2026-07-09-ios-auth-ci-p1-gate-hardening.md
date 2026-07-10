# Plan: iOS Auth And CI Gate Hardening

1. Add failing app tests for stale refreshable current-token access and stale auth commit rejection.
2. Refactor `AppAuthSessionCoordinator` so `accessTokenContext(policy:)` and `currentAccessTokenContext()` share one current-token revalidation path.
3. Add generation-bound auth commit API in `MavioAPIClient` / `UserCore`; make legacy no-context commit unavailable and update tests.
4. Sync `validate-network-ci-config.rb` required app XCTest list with the runner list.
5. Add SwiftPM package required-test guard to `run-network-unit-tests.sh` and validator assertions for that guard.
6. Add package critical coverage guard to `run-network-coverage.sh` and validator assertions for the guard.
7. Run targeted app tests, package tests, validator, and coverage/unit script smoke checks.
8. Run a review pass against changed auth and CI surfaces.
