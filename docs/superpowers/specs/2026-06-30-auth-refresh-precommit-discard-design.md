# Auth Refresh Pre-Commit Discard Design

## Goal

Make iOS and Android auth refresh staging use precise lifecycle ownership: every loaded staged refresh result is either committed or discarded before commit begins. Remove the staged-session cap fallback from both app coordinators.

## Background

Both platforms split refresh into load and commit:

1. `loadRefreshedSession` calls the refresh endpoint, stages the returned token, and returns an `AuthSessionRefreshResult` with a `refreshID`.
2. `TokenRefreshCoordinator` waits until a refresh flight has an observed commit point.
3. `commitRefreshedSession` consumes the staged token for `refreshID` and writes it to `userCore`.

The current design has no precise cleanup for a loaded result when cancellation, close, or a no-waiter flight happens after load succeeds but before commit starts. iOS and Android currently rely on `maxStagedLoadedSessionCount` / `MaxStagedLoadedSessionCount` and `purgeStagedLoadedSessionsIfNeeded`, which bounds memory but does not model the loaded result lifecycle.

Android previously removed the discard API in `docs/superpowers/issues/2026-06-26-android-refresh-discard-removal.md` to match the then-current iOS behavior. This design intentionally reverses that direction: both platforms now restore discard as explicit pre-commit cleanup.

## Decisions

Use the smallest API change that represents the lifecycle: add `discardLoadedSession` to the refresh loading boundary on both platforms.

Discard is best-effort and non-throwing. It must not update `userCore`, must not hide or replace the original cancellation or refresh error, and must be safe when the result was already committed, already discarded, or has no `refreshID`.

The coordinator owns the decision to discard only while the loaded result is still pre-commit. Once `beginCommitIfObserved` succeeds, the coordinator no longer discards that result. From that point, `commitRefreshedSession` owns consuming the staged token or reporting a commit-stage failure.

The app coordinator owns staged-token storage. It removes exact staged entries by `refreshID`, clears all staged entries on session invalidation and close, and no longer purges by count.

## API Shape

iOS adds a method to the SPI loading protocol:

```swift
@_spi(AuthSessionRefreshLoading)
public protocol AuthSessionRefreshLoading: Sendable {
    func loadRefreshedSession() async throws -> AuthSessionRefreshResult
    func discardLoadedSession(_ result: AuthSessionRefreshResult) async
    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
}
```

`AuthSessionRefreshCallbacks` adds:

```swift
public let discardLoadedSession: @Sendable (AuthSessionRefreshResult) async -> Void
```

`CoordinatedAuthSession` forwards the callback through its `AuthSessionRefreshLoading` conformance.

Android mirrors the same API:

```kotlin
data class AuthSessionRefreshCallbacks(
    val currentAccessToken: suspend () -> String?,
    val isAccessTokenNearlyExpired: suspend () -> Boolean,
    val loadRefreshedSession: suspend () -> AuthSessionRefreshResult,
    val discardLoadedSession: suspend (AuthSessionRefreshResult) -> Unit,
    val commitRefreshedSession: suspend (AuthSessionRefreshResult) -> Unit,
    val handleRefreshFailure: suspend () -> Unit
)

interface AuthSessionRefreshLoading {
    suspend fun loadRefreshedSession(): AuthSessionRefreshResult
    suspend fun discardLoadedSession(result: AuthSessionRefreshResult)
    suspend fun commitRefreshedSession(result: AuthSessionRefreshResult)
}
```

`CoordinatedAuthSession` forwards `discardLoadedSession`.

## Coordinator Flow

`TokenRefreshCoordinator.startFlight` keeps its existing single-flight and waiter behavior. The operation changes only around the load-to-commit boundary:

1. Load with existing retry behavior.
2. Store the returned `AuthSessionRefreshResult` in a local variable.
3. Run the existing pre-commit cancellation checks and hooks.
4. Call `beginCommitIfObserved`.
5. If any step after load and before successful `beginCommitIfObserved` throws or is cancelled, call `discardLoadedSession(result)` and rethrow the original error.
6. Once `beginCommitIfObserved` succeeds, call `commitRefreshedSession(result)`.
7. If commit throws, keep wrapping it as a commit-stage error.
8. Do not call discard after commit begins.

Android must run discard from the pre-commit error path in `NonCancellable` so cleanup still runs when the waiter cancellation is the original cause. iOS discard is non-throwing and should be awaited before rethrowing the original error.

The failure-stage invariant remains:

- Pre-commit cancellation, close, no-waiter, or refresh failure is refresh/cancellation stage and may discard a loaded result.
- Commit errors after `beginCommitIfObserved` are commit stage and never trigger coordinator-owned discard.

## App Coordinator Behavior

iOS `AppAuthSessionCoordinator`:

- Remove `maxStagedLoadedSessionCount`.
- Remove `purgeStagedLoadedSessionsIfNeeded`.
- Keep `loadRefreshedSession` staging by new `refreshID`.
- Add `discardLoadedSession(_:)` that removes `stagedLoadedSessions[refreshID]` when `refreshID` exists.
- Keep `commitRefreshedSession(_:)` requiring a matching staged `refreshID`; missing, nil, repeated, discarded, or closed commits throw `staleRefreshCommit`.
- Clear `stagedLoadedSessions` in `handleRefreshFailure`.

Android `AppAuthSessionCoordinator`:

- Remove `MaxStagedLoadedSessionCount`.
- Remove `purgeStagedLoadedSessionsIfNeeded`.
- Keep `loadRefreshedSession` staging by new `refreshID`.
- Add `discardLoadedSession(result)` using the existing mutex:

```kotlin
override suspend fun discardLoadedSession(result: AuthSessionRefreshResult) {
    mutex.withLock {
        result.refreshID?.let { stagedLoadedSessions.remove(it) }
    }
}
```

- Keep `commitRefreshedSession(result)` requiring a matching staged `refreshID`; missing, nil, repeated, discarded, or closed commits throw `StaleRefreshCommit`.
- Clear `stagedLoadedSessions` in `handleRefreshFailure`, `close`, and `closeAndDrain`.
- Discard after close must still attempt cleanup and not throw.

## Behavioral Requirements

1. Load succeeds then the refresh flight is cancelled before commit begins: coordinator calls discard, no commit happens, and later commit of the discarded result is stale.
2. Load succeeds then `beginCommitIfObserved` succeeds: later waiter cancellation does not call discard, and commit drains or reports a commit-stage error.
3. Commit succeeds then discard receives the same result: discard is a no-op and does not affect `userCore`.
4. Repeating commit with the same result is stale.
5. Commit with missing or nil `refreshID` is stale.
6. Session refresh failure and session invalidation clear staged loaded sessions.
7. Android close paths clear staged loaded sessions.
8. The staged-session cap behavior no longer exists and should not have tests.
9. Single-flight behavior remains: concurrent refresh callers share one load and one commit.
10. Failure-stage behavior remains: pre-commit failures are refresh/cancellation stage; commit failures are commit stage.

## Test Strategy

iOS package tests in `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift` should cover:

- Pre-commit cancellation after load calls discard and not commit.
- Cancellation after commit begins does not call discard.
- Commit failure after commit begins remains `TokenRefreshFlightFailureStage.commit`.
- Concurrent callers still share one load and one commit.

iOS app tests in `MavioTests/NetworkWiringTests.swift` or the existing app-auth coordinator test area should cover:

- `discardLoadedSession` makes later commit stale.
- `discardLoadedSession` after commit is no-op and does not change `userCore`.
- Repeated commit is stale.
- Nil `refreshID` commit is stale.
- `handleRefreshFailure` clears staged sessions.
- Remove the cap test named around bounding abandoned staged refreshes.

Android network tests in `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt` should cover:

- Pre-commit cancellation after load calls discard and not commit.
- Cancellation after commit begins does not call discard.
- Commit failure after commit begins remains `TokenRefreshFailureStage.Commit`.
- Concurrent callers still share one load and one commit.

Android app tests in `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt` should cover:

- `discardLoadedSession` makes later commit stale.
- `discardLoadedSession` after commit is no-op and does not change `userCore`.
- Repeated commit is stale.
- Nil `refreshID` commit is stale.
- `handleRefreshFailure`, `close`, and `closeAndDrain` clear staged sessions.
- Remove the cap test named `staged refresh sessions are capped and oldest stale commit throws`.

## Verification

Run focused iOS package tests:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Run the available iOS app test target that contains `NetworkWiringTests` / app auth coordinator tests. If the local environment does not expose a stable XCTest scheme, report the exact command attempted and the failure.

Run focused Android tests:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest

JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

## Non-Goals

- Do not change refresh endpoint behavior.
- Do not change 401 replay behavior.
- Do not change transport retry behavior.
- Do not introduce a lease object or new staged-session abstraction.
- Do not refactor unrelated app auth lifecycle code.
- Do not change unrelated network contract fixtures, docs, or submodule work already present in the worktree.

## Self-Review

- No placeholders remain.
- The design is intentionally narrow: it adds one lifecycle callback and removes the staged cap fallback.
- The API is aligned across iOS and Android.
- The coordinator/app ownership boundary is explicit.
- The historical Android discard removal is acknowledged and superseded by this design.
- Verification covers both coordinator state-machine behavior and app staged-token storage behavior.
