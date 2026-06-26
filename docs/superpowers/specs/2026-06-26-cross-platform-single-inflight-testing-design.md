# Cross-Platform Single-Inflight Network Testing Design

## Summary

Design a B+C test strategy for token refresh single-inflight behavior across iOS and Android.

The deterministic contract suite is the source of truth for concurrency semantics. Real backend opt-in tests prove that the same behavior survives the full app networking path against `http://testing.api.mavio.ai:9000`.

## Goals

- Cover single-inflight refresh behavior across iOS and Android with equivalent tests.
- Prove that concurrent refresh callers share one refresh load and one commit.
- Prove that request pipeline refresh behavior is correct for proactive refresh, `401` replay, cancellation, and refresh failure notification.
- Prove app glue does not corrupt token state when multiple app surfaces request protected data at the same time.
- Add a small set of opt-in real backend tests that validate the integrated lifecycle without making external state part of default unit test stability.

## Non-Goals

- Do not use real backend tests to prove every edge case. Mocked tests own precise concurrency assertions.
- Do not broaden production networking APIs only for tests unless the same seam already exists on both platforms.
- Do not make real backend tests part of default local unit test runs.
- Do not test backend business rules unrelated to client network refresh coordination.

## Test Architecture

The suite has four layers.

### 1. Coordinator Layer

Scope:
- iOS `TokenRefreshCoordinatorTests`
- Android `TokenRefreshCoordinatorTest`

Purpose:
Verify the single-inflight primitive independently from request transport, app state, and endpoint replay policy.

Required scenarios:
- Concurrent callers sharing one scope join one refresh flight.
- Shared success calls `loadRefreshedSession` once and `commitRefreshedSession` once.
- All waiters receive the same refreshed token after commit succeeds.
- Shared refresh failure is broadcast to all waiters.
- A shared failure report gate allows refresh failure notification once per flight.
- One cancelled waiter does not cancel a shared flight with surviving waiters.
- All waiters cancelled before commit cancel the flight and do not commit.
- Cancellation after commit begins does not stop commit.
- Commit failure is broadcast to all waiters.
- Commit-started cancellation returns the correct result: cancellation when commit succeeds, commit error when commit fails.
- A cancelled flight does not accept later waiters.
- A completed flight is cleared so later callers start a new flight.
- Separate scopes do not share refresh flights.

Core assertions:
- Load count.
- Commit count.
- Active waiter count at the gate.
- Final token state.
- Error identity or error class.
- Failure notification gate count.

### 2. Pipeline Layer

Scope:
- iOS `EndpointAuthPolicyTests`
- Android `NetworkPipelineTest`

Purpose:
Verify `NetworkClient.send`, `refreshTokenIfNeeded`, proactive refresh, and `401` replay use the single-inflight contract correctly.

Required scenarios:
- Many concurrent refreshable GET requests receive `401`, share one force refresh, and replay with the new token.
- `refreshTokenIfNeeded()` and a refreshable request share the same proactive refresh.
- Proactive refresh and `401`-triggered refresh converge on the same flight when they overlap.
- Replay returning `401` is terminal and reports refresh failure once.
- Replay returning an oversized terminal body applies endpoint body-limit semantics and reports once.
- Refreshable POST or body endpoints do not replay by default.
- Endpoints with replay policy `.never` do not refresh replay.
- `.noRefresh` refresh endpoints use the current token and never recurse into refresh.
- Proactive refresh failure with a non-terminal local error uses the current token when allowed.
- Proactive refresh unauthorized stops the protected request and reports refresh failure once.
- Cancellation before token read, after token read, after first `401`, and while awaiting refresh never starts extra refresh work.
- Transport retry and auth replay budgets stay independent.

Core assertions:
- Authorization header sequence.
- Request count.
- Refresh load count.
- Commit count.
- Failure notification count.
- Replay count.
- Terminal error type and retained body.
- Logs include refresh diagnostics only where expected.

### 3. App Glue Layer

Scope:
- iOS `NetworkWiringTests` and app auth coordinator tests.
- Android `AppAuthSessionCoordinatorTest` and `MavioAPIClientTest`.

Purpose:
Verify application-facing networking uses the same refresh session and does not corrupt user state when several app surfaces race.

Required scenarios:
- App startup or foreground calls `refreshTokenIfNeeded` while home, profile, and credits requests start; all share one refresh.
- `MavioAPIClient.shared` and direct test clients route through the intended auth session.
- Loaded refresh sessions are staged before commit.
- Only the matching staged refresh ID can commit.
- Reusing a consumed, missing, or evicted staged refresh ID fails without changing current token.
- Abandoned staged refreshes are bounded.
- Refresh unauthorized clears session and triggers login flow once.
- Concurrent protected app requests after a successful refresh all observe the committed token.
- Sign out, delete account, change email, or change password racing with refresh has explicit expected behavior: the session-ending operation wins and no stale refresh may restore an invalid token.

Core assertions:
- UserCore token value.
- Login redirect or clear-session call count.
- Staged refresh count.
- Shared client auth session identity.
- Refresh loader invocation count.

### 4. Real Backend Opt-In Layer

Scope:
- iOS `RealBackendLifecycleTests`
- Android JVM `RealBackendLifecycleSmokeTest`
- Android instrumentation `RealBackendInstrumentedTest`
- Cross-platform runner `Scripts/run-cross-platform-network-tests.sh`

Purpose:
Prove the integrated lifecycle can perform real refresh and protected requests on both platforms.

Required scenarios:
- Disposable account registration, sign-in, refresh session, protected fetch, profile update, password change, login with changed password, and cleanup continue to pass.
- After sign-in, concurrent protected reads such as `me`, `listSessions`, and `listCredits` succeed with the same session.
- Concurrent `refreshTokenIfNeeded`, `me`, and `updateProfile` succeed and leave the final identity matching the disposable account.
- Explicit refresh followed by concurrent protected requests uses the refreshed token.
- Cleanup uses the latest valid token and verifies the disposable account is gone.

Real backend rules:
- Tests run only when `MAVIO_RUN_REAL_BACKEND_TESTS=1`.
- Tests must generate disposable accounts and never reuse user credentials as mutable test accounts.
- Tests must not log JWTs, passwords, refresh IDs, or bearer tokens.
- Tests must prefer deterministic mock assertions for exact refresh counts. Real backend tests assert behavior and cleanup, not exact backend internal call counts.

## Cross-Platform Parity Matrix

| Scenario group | iOS target | Android target | Default run | Real backend |
| --- | --- | --- | --- | --- |
| Coordinator single-inflight | `TokenRefreshCoordinatorTests` | `TokenRefreshCoordinatorTest` | Yes | No |
| Coordinated auth session | `CoordinatedAuthSessionTests` | `TokenRefreshCoordinatorTest` / auth tests | Yes | No |
| Pipeline proactive refresh | `EndpointAuthPolicyTests` | `NetworkPipelineTest` | Yes | No |
| Pipeline `401` replay | `EndpointAuthPolicyTests` | `NetworkPipelineTest` | Yes | No |
| Pipeline cancellation | `EndpointAuthPolicyTests` | `NetworkPipelineTest` | Yes | No |
| App coordinator staging | `NetworkWiringTests` | `AppAuthSessionCoordinatorTest` | Yes | No |
| Shared client wiring | `NetworkWiringTests` | `MavioAPIClientTest` | Yes | No |
| Real lifecycle | `RealBackendLifecycleTests` | JVM and instrumentation tests | Opt-in runner | Yes |

## Priority

P0:
- Cross-platform coordinator parity for separate scopes and completed-flight new-flight behavior.
- Pipeline overlap between `refreshTokenIfNeeded()` and protected requests.
- Pipeline overlap between proactive refresh and `401` replay.
- App glue racing foreground refresh with protected requests.
- Real backend concurrent protected reads after refresh.

P1:
- Session-ending operations racing with refresh.
- Terminal replay body-limit failures across concurrent callers.
- Shared client override and production shared facade concurrency.
- Android instrumentation coverage for the real backend concurrent scenario.

P2:
- Stress-style deterministic tests with 50 to 100 concurrent callers.
- Additional endpoint families such as credits, sessions, profile update, password change, and account deletion in real backend opt-in tests.

## Acceptance Criteria

- Every P0 scenario has an iOS and Android deterministic test, or a documented reason why the platform does not expose that layer.
- Real backend opt-in tests include at least one concurrent protected-request scenario on iOS and Android.
- The cross-platform runner continues to summarize phase-level pass/fail and log paths.
- Default unit tests remain deterministic and do not require backend availability.
- No test logs expose sensitive token or credential values.
