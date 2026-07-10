# Network Review Remediation Batch 11 Plan

## Phase 1: Android manual refresh cleanup

1. Add tests proving manual `refreshTokenIfNeeded()` throws the original error when cleanup throws and suppresses cleanup.
2. Keep tests proving fatal and cancellation cleanup still win.
3. Update `NetworkClient.notifyRefreshFailurePreservingFatal(...)`.
4. Run targeted `NetworkPipelineTest` tests.

## Phase 2: Login-required idempotency

1. Add iOS and Android tests for a second refresh failure after login-required state.
2. Update iOS and Android `UserCore` generation-conditional login-required clear methods.
3. Run app-networking and iOS wiring targeted tests.

## Phase 3: API surface hardening

1. Android: make `MavioAPIClient.makeTestingClient(...)` internal and update tests/docs.
2. iOS: change `NetworkClient` to a final class and update copy-semantics tests to source-shape/reference-semantics tests.
3. iOS: make `ProxymanDelegate` internal and update source-shape tests.
4. Run targeted source-shape and package tests.

## Phase 4: Fixture pin sequencing

1. Re-check iOS HEAD and Android `ios-ref.txt`.
2. If iOS changes are uncommitted, leave pin unchanged and record as blocked by commit order.
3. If committed, update Android pin and run mirror validation.

## Phase 5: Review

1. Run focused test suites.
2. Dispatch subagents for Android auth/API, iOS lifecycle/API, and parity/CI sequencing review.
3. Fix review findings or record explicit deferrals.
