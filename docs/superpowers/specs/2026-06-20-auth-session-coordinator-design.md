# Auth Session Coordinator Design

## Goal

Replace the token provider boundary with an explicit auth session coordinator so token refresh results cannot be committed after cancellation, logout, or account/session invalidation.

## Scope

This first token remediation batch covers the auth session boundary only:

- Token refresh loading and token/session committing are separate operations.
- Network code no longer depends on a provider whose `refreshToken()` can mutate session state before returning.
- Refresh-failure handling moves out of token storage and into an auth session coordinator.
- App wiring migrates from `AppTokenProvider` to `AppAuthSessionCoordinator`.

These findings are intentionally out of scope for this batch: session cache defaults, header value validation, upload method guards, URL logging policy, and transport error classification.

## Decisions

Use a breaking-change API cleanup instead of preserving the old `TokenProviding` surface.

The package introduces `AuthSessionCoordinating` as the single network-facing authentication boundary. It owns reading the current token, checking expiry, loading a refreshed auth session, committing a refreshed auth session, and handling terminal refresh failure.

Refresh loading must not persist token/session state. Commit is a separate call that only happens inside the shared refresh flight after cancellation checks and an active-observer gate. If every waiter for a refresh flight cancels before that gate is entered, the refresh task may still finish if the loader is non-cooperative, but its result is discarded and never committed.

`handleRefreshFailure()` keeps the current terminal failure semantics: a failed refresh flight notifies once, and independent later failed flights can notify again. The difference is ownership: the auth session coordinator handles session invalidation instead of a token provider callback.

## API Shape

The new package-level API is:

```swift
public protocol AuthSessionCoordinating: Sendable {
    func currentAccessToken() async -> String?
    func isAccessTokenNearlyExpired() async -> Bool

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult
    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
    func handleRefreshFailure() async
}

public struct AuthSessionRefreshResult: Sendable, Equatable {
    public let accessToken: String
    public let refreshID: UInt64?

    public init(accessToken: String, refreshID: UInt64? = nil) {
        self.accessToken = accessToken
        self.refreshID = refreshID
    }
}
```

`NetworkClient` initializers replace `tokenProvider:` with `authSession:`. The package does not keep a production compatibility initializer for the old token provider API.

`TokenRefreshCoordinator` continues to provide single-flight refresh coordination. Its flight operation loads a refreshed session, checks cancellation, verifies under the flight lock that at least one waiter is still active, marks commit as begun, commits that result exactly once, checks cancellation again, then returns `AuthSessionRefreshResult` through `TokenRefreshFlightContext`.

`NetworkClient` does not commit per waiter. Retry requests use `result.accessToken` from the already committed refresh flight. If all waiters cancel after load returns but before the flight enters its commit point-of-no-return, the flight discards the result and never calls `commitRefreshedSession(_:)`.

## App Wiring

`AppAuthSessionCoordinator` replaces `AppTokenProvider`.

It depends on `UserCore` and a refresh loader:

```swift
public struct AppAuthSessionCoordinator: MavioNetwork.AuthSessionCoordinating {
    private let userCore: UserCore
    private let refreshSessionLoader: @Sendable () async throws -> Token
}
```

Behavior:

- `currentAccessToken()` reads `UserCore.currentToken()?.token`.
- `isAccessTokenNearlyExpired()` delegates to `UserCore.isTokenNearlyExpired()`.
- `loadRefreshedSession()` calls the refresh endpoint loader and returns `AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)` without updating `UserCore`.
- `commitRefreshedSession(_:)` checks cancellation and writes the refreshed token to `UserCore`.
- `handleRefreshFailure()` clears the session and triggers the current login transition hook.

Because `AuthSessionRefreshResult` carries only the access token plus an optional correlation id, the app coordinator stores the most recent loaded `Token` internally until commit and assigns a per-load `refreshID`. If a later refresh loads a newer token before an older commit attempt, only the result whose `refreshID` matches the current staged token may be committed. This avoids committing stale metadata such as `expiresAt`, including when two refresh loads return the same access token string with different metadata.

## Behavioral Requirements

1. Cancelling all waiters for a refresh flight before the commit point-of-no-return prevents `commitRefreshedSession(_:)`, even if `loadRefreshedSession()` ignores cancellation and later returns a token.
2. A successful proactive refresh is committed exactly once by the shared refresh flight before the request is prepared with the refreshed token.
3. A successful 401 refresh is committed exactly once by the shared refresh flight before retrying with the refreshed token.
4. Concurrent refreshable requests still share one load flight within a refresh scope.
5. A refresh failure that should invalidate auth calls `handleRefreshFailure()` once per failed refresh flight.
6. Transient refresh failures still propagate without auth invalidation, matching the existing classification.
7. `refreshTokenIfNeeded()` returns the current valid token without loading or committing refresh state.
8. App wiring builds refresh transport from the same dependencies as the client being constructed.
9. No production source continues to reference `TokenProviding` or `AppTokenProvider`.

## Test Strategy

Use TDD with vertical slices:

1. Add a failing package test proving a non-cooperative cancelled refresh load does not commit a returned token.
2. Migrate a 401 retry test to `AuthSessionCoordinating` and prove the shared flight commits once before retry uses the new token.
3. Migrate concurrent refresh tests and prove single-flight load plus one commit per successful refresh flight, not one commit per waiter.
4. Migrate refresh failure tests and prove `handleRefreshFailure()` gate behavior is unchanged.
5. Add commit failure tests proving cancellation and non-cancellation commit errors are broadcast to all waiters, and a later refresh starts a new flight.
6. Add app wiring tests proving `AppAuthSessionCoordinator.loadRefreshedSession()` does not write `UserCore`, while `commitRefreshedSession(_:)` does.
7. Add source/API tests proving old production `TokenProviding` and `AppTokenProvider` references are gone.

Verification commands:

```bash
swift test
RUN_COMPILE_PROBES=1 swift test
```

Run both from `Packages/MavioNetwork`.

For app wiring, run the available Mavio XCTest target if the workspace exposes a stable scheme in this environment. If command-line app tests are unavailable, report that explicitly with the reason.

## Non-Goals

- Do not solve URLSession cache policy in this batch.
- Do not change header validation, URL redaction, upload method guards, or transport error classification.
- Do not preserve source compatibility for `NetworkClient(tokenProvider:)`.
- Do not introduce a full UI routing abstraction beyond moving terminal auth failure handling onto the app auth session coordinator.

## Self-Review

- No placeholder requirements remain.
- The design is focused on one auth-session boundary change and does not mix in unrelated network review findings.
- The selected approach is intentionally breaking and matches the user's green engineering preference.
- The cancellation safety requirement is structural: refresh loading cannot commit session state, and the refresh flight commits exactly once only after cancellation checks and an active-observer gate.
- Environment note: `/Users/leoqin/Developer/Mavio/mavio_ios` is not a git repository in this workspace, so the design document cannot be committed from this session.
