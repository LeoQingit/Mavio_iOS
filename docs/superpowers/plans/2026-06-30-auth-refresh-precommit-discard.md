# Auth Refresh Pre-Commit Discard Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make iOS and Android auth refresh staging consume every loaded staged result by exact commit or pre-commit discard, then remove the staged-session cap fallback.

**Architecture:** Restore a small `discardLoadedSession` callback on each platform's auth refresh loading boundary. `TokenRefreshCoordinator` calls discard only after load succeeds and before `beginCommitIfObserved` succeeds; app coordinators remove exact staged entries by `refreshID` and clear staged maps on invalidation/close paths.

**Tech Stack:** Swift Package Manager/XCTest for iOS network tests, Xcode/XCTest app tests for iOS app wiring, Kotlin/JVM with Gradle/JUnit/coroutines tests for Android, local markdown issue tracker under `mavio_ios/docs/superpowers/issues`.

---

## File Structure

- Spec: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`
- Plan: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`
- Phase issues: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-*.md`
- iOS network package:
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
  - Modify test helper conformers as needed in `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests`
- iOS app:
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Android network package:
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
  - Modify Android network test callback call sites as needed under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network`
- Android app:
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
  - Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

Use this Android Java environment for all Gradle commands:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH"
```

Before editing, note existing unrelated dirty work in both roots and submodules. Only stage files listed in each task.

## To-Issues Phase Breakdown

1. **iOS network pre-commit discard callback**
   - Type: AFK
   - Blocked by: None
   - User stories covered: staged iOS refresh result is discarded when load succeeds but commit never starts; commit-stage errors stay commit-stage; single-flight does not regress.

2. **iOS app staged refresh exact lifecycle**
   - Type: AFK
   - Blocked by: iOS network pre-commit discard callback
   - User stories covered: iOS app removes exact staged result on discard, removes cap fallback, clears staged results on refresh failure.

3. **Android network pre-commit discard callback**
   - Type: AFK
   - Blocked by: None
   - User stories covered: Android network restores discard API, calls it under `NonCancellable` before commit, preserves commit-stage and single-flight behavior.

4. **Android app staged refresh exact lifecycle**
   - Type: AFK
   - Blocked by: Android network pre-commit discard callback
   - User stories covered: Android app removes exact staged result on discard, removes cap fallback, clears staged results on failure and close.

5. **Cross-platform verification and cleanup**
   - Type: AFK
   - Blocked by: all implementation slices
   - User stories covered: focused iOS and Android tests pass, cap behavior is removed from tests/docs touched by this work, unrelated dirty files are not staged.

## Task 1: Publish Local Phase Issues

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-ios-network.md`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-ios-app.md`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-android-network.md`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-android-app.md`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-verification.md`

- [ ] **Step 1: Create iOS network issue**

Create `docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-ios-network.md`:

```markdown
Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Restore the iOS network auth refresh discard callback and make `TokenRefreshCoordinator` call it only for loaded results that fail or cancel before `beginCommitIfObserved` succeeds.

## Acceptance criteria

- [ ] `AuthSessionRefreshLoading`, `AuthSessionRefreshCallbacks`, and `CoordinatedAuthSession` expose and forward `discardLoadedSession`.
- [ ] Pre-commit cancellation after load calls discard and does not commit.
- [ ] Cancellation after commit begins does not call discard.
- [ ] Commit failures after commit begins remain `TokenRefreshFlightFailureStage.commit`.
- [ ] Focused `TokenRefreshCoordinatorTests` pass.

## Blocked by

None - can start immediately.
```

- [ ] **Step 2: Create iOS app issue**

Create `docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-ios-app.md`:

```markdown
Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Make iOS `AppAuthSessionCoordinator` discard exact staged refresh results by `refreshID`, remove the staged-session cap fallback, and clear staged results when refresh failure invalidates the session.

## Acceptance criteria

- [ ] `discardLoadedSession(_:)` removes only the staged entry for `result.refreshID`.
- [ ] Committing a discarded, repeated, missing, or nil `refreshID` result is stale.
- [ ] Discard after commit is a no-op and does not change `userCore`.
- [ ] `handleRefreshFailure()` clears staged refresh results.
- [ ] The cap constant, purge helper, and cap behavior test are removed.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-ios-network.md`
```

- [ ] **Step 3: Create Android network issue**

Create `docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-android-network.md`:

```markdown
Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Restore the Android network auth refresh discard callback and make `TokenRefreshCoordinator` call it under `NonCancellable` only for loaded results that fail or cancel before `beginCommitIfObserved` succeeds.

## Acceptance criteria

- [ ] `AuthSessionRefreshLoading`, `AuthSessionRefreshCallbacks`, and `CoordinatedAuthSession` expose and forward `discardLoadedSession`.
- [ ] Pre-commit cancellation after load calls discard and does not commit.
- [ ] Cancellation after commit begins does not call discard.
- [ ] Commit failures after commit begins remain `TokenRefreshFailureStage.Commit`.
- [ ] Focused `TokenRefreshCoordinatorTest` passes.

## Blocked by

None - can start immediately.
```

- [ ] **Step 4: Create Android app issue**

Create `docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-android-app.md`:

```markdown
Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Make Android `AppAuthSessionCoordinator` discard exact staged refresh results by `refreshID`, remove the staged-session cap fallback, and clear staged results on refresh failure and close.

## Acceptance criteria

- [ ] `discardLoadedSession(result)` removes only the staged entry for `result.refreshID`.
- [ ] Committing a discarded, repeated, missing, or nil `refreshID` result is stale.
- [ ] Discard after commit is a no-op and does not change `userCore`.
- [ ] `handleRefreshFailure()`, `close()`, and `closeAndDrain()` clear staged refresh results.
- [ ] The cap constant, purge helper, and cap behavior test are removed.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-android-network.md`
```

- [ ] **Step 5: Create verification issue**

Create `docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-verification.md`:

```markdown
Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Run focused cross-platform verification after all implementation slices land and confirm no cap fallback or unrelated staged files remain.

## Acceptance criteria

- [ ] iOS focused package tests pass.
- [ ] Available iOS app auth tests pass or the exact environment limitation is recorded.
- [ ] Android network focused tests pass.
- [ ] Android app networking focused tests pass.
- [ ] `rg` finds no `maxStagedLoadedSessionCount`, `MaxStagedLoadedSessionCount`, or `purgeStagedLoadedSessionsIfNeeded` in production or relevant tests.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-ios-network.md`
- `2026-06-30-auth-refresh-precommit-discard-ios-app.md`
- `2026-06-30-auth-refresh-precommit-discard-android-network.md`
- `2026-06-30-auth-refresh-precommit-discard-android-app.md`
```

- [ ] **Step 6: Commit phase issues**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git add docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-*.md
git commit -m "docs: split auth refresh discard phases"
```

Expected: commit includes only the five new issue files.

## Task 2: iOS Network Discard API and Coordinator

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Modify: other test helper files in `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests` only when the compiler requires the new callback or protocol method.

- [ ] **Step 1: Write the failing coordinator discard test**

Add this test near `testCancellingAllWaitersAfterLoadBeforeCommitDoesNotCallCommit` in `TokenRefreshCoordinatorTests.swift`:

```swift
func testCancellingAllWaitersAfterLoadBeforeCommitDiscardsLoadedSession() async throws {
    let beforeCommitEntered = expectation(description: "before commit entered")
    let beforeCommitGate = AsyncGate()
    let authSession = CommitTrackingAuthSession()
    let coordinator = TokenRefreshCoordinator(afterPreCommitCancellationCheck: {
        beforeCommitEntered.fulfill()
        await beforeCommitGate.wait()
    })
    let scope = TokenRefreshScope()

    let waiter = Task {
        try await coordinator.refresh(using: authSession, scope: scope)
    }

    await fulfillment(of: [beforeCommitEntered], timeout: 1.0)
    waiter.cancel()
    await waitUntilActiveWaiterCountEquals(0, coordinator: coordinator, scope: scope)
    await beforeCommitGate.open()

    await XCTAssertThrowsCancellationErrorAsync {
        _ = try await waiter.value
    }

    let state = await authSession.state
    XCTAssertEqual(state.loadCallCount, 1)
    XCTAssertEqual(state.discardCallCount, 1)
    XCTAssertEqual(state.commitCallCount, 0)
    XCTAssertEqual(state.currentToken, "old-token")
}
```

Update `CommitTrackingAuthSession.State` and actor storage to include `discardCallCount`, but do not implement production discard yet:

```swift
struct State: Equatable {
    var currentToken: String
    var loadCallCount: Int
    var discardCallCount: Int
    var commitCallCount: Int
    var handleRefreshFailureCallCount: Int
}

private var discardCallCount = 0
```

Add a temporary method to the helper so the test compiles once the protocol method is added:

```swift
func discardLoadedSession(_ result: AuthSessionRefreshResult) async {
    discardCallCount += 1
}
```

- [ ] **Step 2: Run focused iOS network tests and verify RED**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter TokenRefreshCoordinatorTests/testCancellingAllWaitersAfterLoadBeforeCommitDiscardsLoadedSession
```

Expected: FAIL after the API is added because `discardCallCount` remains `0`.

- [ ] **Step 3: Add iOS refresh discard API**

In `AuthSessionCoordinating.swift`, change `AuthSessionRefreshLoading` to:

```swift
@_spi(AuthSessionRefreshLoading)
public protocol AuthSessionRefreshLoading: Sendable {
    func loadRefreshedSession() async throws -> AuthSessionRefreshResult
    func discardLoadedSession(_ result: AuthSessionRefreshResult) async
    func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws
}
```

Add callback storage:

```swift
public let discardLoadedSession: @Sendable (AuthSessionRefreshResult) async -> Void
```

Update the initializer signature and assignments:

```swift
public init(
    currentAccessToken: @escaping @Sendable () async -> String?,
    isAccessTokenNearlyExpired: @escaping @Sendable () async -> Bool,
    loadRefreshedSession: @escaping @Sendable () async throws -> AuthSessionRefreshResult,
    discardLoadedSession: @escaping @Sendable (AuthSessionRefreshResult) async -> Void,
    commitRefreshedSession: @escaping @Sendable (AuthSessionRefreshResult) async throws -> Void,
    handleRefreshFailure: @escaping @Sendable () async -> Void
) {
    self.currentAccessToken = currentAccessToken
    self.isAccessTokenNearlyExpired = isAccessTokenNearlyExpired
    self.loadRefreshedSession = loadRefreshedSession
    self.discardLoadedSession = discardLoadedSession
    self.commitRefreshedSession = commitRefreshedSession
    self.handleRefreshFailure = handleRefreshFailure
}
```

Forward from `CoordinatedAuthSession`:

```swift
public func discardLoadedSession(_ result: AuthSessionRefreshResult) async {
    await callbacks.discardLoadedSession(result)
}
```

- [ ] **Step 4: Update iOS callback call sites and test helpers**

For every `AuthSessionRefreshCallbacks(` call site in iOS package tests, add a no-op or spy forwarding closure between `loadRefreshedSession` and `commitRefreshedSession`.

Use this no-op for tests that do not inspect discard:

```swift
discardLoadedSession: { _ in },
```

Use this forwarding closure in `CoordinatedAuthSessionTests.makeCoordinatedAuthSession`:

```swift
discardLoadedSession: { result in
    await spy.discardLoadedSession(result)
},
```

In `CoordinatedAuthSessionSpy`, add state and method:

```swift
var discardCallCount: Int
```

```swift
private var discardCallCount = 0
```

```swift
func discardLoadedSession(_ result: AuthSessionRefreshResult) async {
    discardCallCount += 1
}
```

For every test type that conforms directly to `AuthSessionRefreshLoading`, add:

```swift
func discardLoadedSession(_ result: AuthSessionRefreshResult) async {}
```

Update `EndpointModelTests.testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation` with these assertions:

```swift
XCTAssertTrue(authSessionSource.contains("func discardLoadedSession(_ result: AuthSessionRefreshResult) async"))
XCTAssertTrue(authSessionSource.contains("public let discardLoadedSession: @Sendable (AuthSessionRefreshResult) async -> Void"))
XCTAssertFalse(coordinatedAuthSessionPublicBody.contains("func discardLoadedSession("))
```

- [ ] **Step 5: Implement iOS pre-commit discard**

In `TokenRefreshCoordinator.startFlight`, replace the operation body with this shape:

```swift
operation: { flight in
    let result = try await Self.loadRefreshedSession(
        using: authSession,
        maxRefreshAttempts: maxRefreshAttempts
    )
    var didBeginCommit = false
    do {
        try Task.checkCancellation()
        await afterPreCommitCancellationCheck?()
        try flight.beginCommitIfObserved()
        didBeginCommit = true
        do {
            try await authSession.commitRefreshedSession(result)
        } catch {
            throw TokenRefreshCommitError(underlying: error)
        }
        try Task.checkCancellation()
        return result
    } catch {
        if !didBeginCommit {
            await authSession.discardLoadedSession(result)
        }
        throw error
    }
},
```

- [ ] **Step 6: Add iOS post-commit no-discard assertion**

In `testCancellingWaiterAfterCommitPointReceivesCancellationWhenCommitSucceeds`, after existing state assertions add:

```swift
XCTAssertEqual(state.discardCallCount, 0)
```

If `BlockingCommitSuccessAuthSession.State` does not yet expose discard count, add the same `discardCallCount` field and method pattern from `CommitTrackingAuthSession`.

- [ ] **Step 7: Run focused iOS network tests and verify GREEN**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Expected: PASS.

- [ ] **Step 8: Commit iOS network slice**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`:

```bash
git status --short
git add Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift \
        Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift \
        Tests/MavioNetworkTests
git commit -m "feat: discard ios loaded refresh before commit"
```

Expected: commit includes only iOS network source and iOS network tests.

## Task 3: iOS App Staged Refresh Lifecycle

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork` gitlink if Task 2 committed in the submodule.

- [ ] **Step 1: Replace the cap test with a discard stale test**

In `NetworkWiringTests.swift`, delete `testAppAuthSessionCoordinatorBoundsAbandonedStagedRefreshes` and add:

```swift
func testAppAuthSessionCoordinatorDiscardMakesLoadedRefreshCommitStale() async throws {
    let userCore = UserCore.shared
    await userCore.clearSession()
    let token = jwtDetail(token: "discarded-token", expiresAtUnixSeconds: 4_102_444_800)
    let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
        token
    }

    do {
        let result = try await coordinator.loadRefreshedSession()

        await coordinator.discardLoadedSession(result)

        await XCTAssertThrowsErrorAsync({
            try await coordinator.commitRefreshedSession(result)
        }) { error in
            XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
        }
        let storedToken = await userCore.currentToken()
        XCTAssertNil(storedToken)
        await userCore.clearSession()
    } catch {
        await userCore.clearSession()
        throw error
    }
}
```

- [ ] **Step 2: Add discard-after-commit no-op test**

Add this test near the stale commit tests:

```swift
func testAppAuthSessionCoordinatorDiscardAfterCommitIsNoOp() async throws {
    let userCore = UserCore.shared
    await userCore.clearSession()
    let token = jwtDetail(token: "committed-token", expiresAtUnixSeconds: 4_102_444_800)
    let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
        token
    }

    do {
        let result = try await coordinator.loadRefreshedSession()
        try await coordinator.commitRefreshedSession(result)

        await coordinator.discardLoadedSession(result)

        XCTAssertEqual(await userCore.currentToken()?.token, "committed-token")
        await userCore.clearSession()
    } catch {
        await userCore.clearSession()
        throw error
    }
}
```

- [ ] **Step 3: Add refresh failure clears staged test**

Add this test near `testAppAuthSessionCoordinatorRefreshFailureCanClearSessionAndReturnToLogin`:

```swift
func testAppAuthSessionCoordinatorRefreshFailureClearsStagedRefreshSessions() async throws {
    let userCore = UserCore.shared
    await userCore.clearSession()
    let token = jwtDetail(token: "staged-token", expiresAtUnixSeconds: 4_102_444_800)
    let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
        token
    }

    do {
        let result = try await coordinator.loadRefreshedSession()

        await coordinator.handleRefreshFailure()

        await XCTAssertThrowsErrorAsync({
            try await coordinator.commitRefreshedSession(result)
        }) { error in
            XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
        }
        await userCore.clearSession()
    } catch {
        await userCore.clearSession()
        throw error
    }
}
```

- [ ] **Step 4: Run iOS app tests and verify RED**

Run the available app test command for this workspace. Start with:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests
```

Expected before implementation: FAIL because `discardLoadedSession` is missing or cap behavior still exists. If the simulator or scheme is unavailable, record the exact failure text and continue with package tests plus source-level compile feedback.

- [ ] **Step 5: Implement iOS app discard and remove cap**

In `AppAuthSessionCoordinator.swift`, update callback construction:

```swift
discardLoadedSession: { [weak self] result in
    await self?.coordinator?.discardLoadedSession(result)
},
```

Remove:

```swift
private static let maxStagedLoadedSessionCount = 8
```

Remove the call:

```swift
purgeStagedLoadedSessionsIfNeeded()
```

Delete the entire `purgeStagedLoadedSessionsIfNeeded()` method.

Add:

```swift
func discardLoadedSession(_ result: AuthSessionRefreshResult) async {
    guard let refreshID = result.refreshID else {
        return
    }
    stagedLoadedSessions.removeValue(forKey: refreshID)
}
```

Update failure handling:

```swift
func handleRefreshFailure() async {
    stagedLoadedSessions.removeAll()
    await userCore.clearSession()
    await userCore.setLoginVC()
}
```

- [ ] **Step 6: Run iOS app-focused verification**

Run the same command from Step 4:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests
```

Expected: PASS, or record the exact environment limitation if the scheme/simulator is unavailable.

- [ ] **Step 7: Commit iOS app slice**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git status --short
git add Mavio/Networking/AppAuthSessionCoordinator.swift \
        MavioTests/NetworkWiringTests.swift \
        Packages/MavioNetwork
git commit -m "feat: discard ios staged refresh sessions"
```

Expected: commit includes only iOS app files and the iOS network gitlink when Task 2 created a submodule commit.

## Task 4: Android Network Discard API and Coordinator

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify other Android network test callback call sites under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network` only when the compiler requires the new callback or method.

- [ ] **Step 1: Write Android failing discard test**

In `TokenRefreshCoordinatorTest.kt`, update the existing `canceling all waiters after load before commit does not commit loaded refresh` test by adding the discard assertion:

```kotlin
assertEquals(1, loader.discardCount)
```

Add discard tracking to `BlockingRefreshLoader`:

```kotlin
private val discardCounter = AtomicInteger()
val discardCount: Int
    get() = discardCounter.get()
```

Add the method:

```kotlin
override suspend fun discardLoadedSession(result: AuthSessionRefreshResult) {
    discardCounter.incrementAndGet()
}
```

- [ ] **Step 2: Add Android post-commit no-discard assertion**

In `cancellation after commit point does not cancel commit or observers`, after each commit-count assertion add:

```kotlin
assertEquals(0, loader.discardCount)
```

and for `failingLoader`:

```kotlin
assertEquals(0, failingLoader.discardCount)
```

- [ ] **Step 3: Add Android network discard API**

In `AuthSession.kt`, update callbacks:

```kotlin
data class AuthSessionRefreshCallbacks(
    val currentAccessToken: suspend () -> String?,
    val isAccessTokenNearlyExpired: suspend () -> Boolean,
    val loadRefreshedSession: suspend () -> AuthSessionRefreshResult,
    val discardLoadedSession: suspend (AuthSessionRefreshResult) -> Unit,
    val commitRefreshedSession: suspend (AuthSessionRefreshResult) -> Unit,
    val handleRefreshFailure: suspend () -> Unit
)
```

Update the loading interface:

```kotlin
interface AuthSessionRefreshLoading {
    suspend fun loadRefreshedSession(): AuthSessionRefreshResult
    suspend fun discardLoadedSession(result: AuthSessionRefreshResult)
    suspend fun commitRefreshedSession(result: AuthSessionRefreshResult)
}
```

Forward from `CoordinatedAuthSession`:

```kotlin
override suspend fun discardLoadedSession(result: AuthSessionRefreshResult) {
    callbacks.discardLoadedSession(result)
}
```

- [ ] **Step 4: Update Android callback call sites and test helpers**

For each `AuthSessionRefreshCallbacks(` call site in Android tests, add:

```kotlin
discardLoadedSession = { loader.discardLoadedSession(it) },
```

or for tests that do not use a loader:

```kotlin
discardLoadedSession = { },
```

For every test class implementing `AuthSessionRefreshLoading`, add:

```kotlin
override suspend fun discardLoadedSession(result: AuthSessionRefreshResult) = Unit
```

- [ ] **Step 5: Implement Android pre-commit discard**

In `TokenRefreshCoordinator.kt`, replace the `operation = { ... }` block with:

```kotlin
operation = {
    val result = loadRefreshedSession(authSession, maxRefreshAttempts)
    var didBeginCommit = false
    try {
        currentCoroutineContext().ensureActive()
        afterPreCommitCancellationCheck?.invoke()
        ensureOpen()
        flight.beginCommitIfObserved()
        didBeginCommit = true
        withContext(NonCancellable) {
            try {
                authSession.commitRefreshedSession(result)
            } catch (error: Exception) {
                throw TokenRefreshCommitError(error)
            }
        }
        result
    } catch (error: Throwable) {
        if (!didBeginCommit) {
            withContext(NonCancellable) {
                authSession.discardLoadedSession(result)
            }
        }
        throw error
    }
},
```

- [ ] **Step 6: Run focused Android network test and verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: PASS.

- [ ] **Step 7: Commit Android network slice**

Run from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`:

```bash
git status --short
git add src/main/kotlin/com/mavio/network/auth/AuthSession.kt \
        src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt \
        src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git commit -m "feat: discard android loaded refresh before commit"
```

Expected: commit includes only Android network source and tests.

## Task 5: Android App Staged Refresh Lifecycle

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` gitlink if Task 4 committed in the submodule.

- [ ] **Step 1: Replace Android cap test with discard stale test**

In `AppAuthSessionCoordinatorTest.kt`, delete `staged refresh sessions are capped and oldest stale commit throws` and add:

```kotlin
@Test
fun `discard loaded refresh session makes later commit stale`() = runTest {
    val userCore = UserCore()
    val coordinator = AppAuthSessionCoordinator(userCore = userCore) {
        jwt("discarded-token")
    }
    val loaded = coordinator.loadRefreshedSession()

    coordinator.discardLoadedSession(loaded)

    assertFailsWith<AppAuthSessionCoordinatorError.StaleRefreshCommit> {
        coordinator.commitRefreshedSession(loaded)
    }
    assertNull(userCore.currentToken())
}
```

- [ ] **Step 2: Add Android discard-after-commit no-op test**

Add:

```kotlin
@Test
fun `discard loaded refresh session after commit is no-op`() = runTest {
    val userCore = UserCore()
    val coordinator = AppAuthSessionCoordinator(userCore = userCore) {
        jwt("committed-token")
    }
    val loaded = coordinator.loadRefreshedSession()

    coordinator.commitRefreshedSession(loaded)
    coordinator.discardLoadedSession(loaded)

    assertEquals("committed-token", userCore.currentToken()?.token)
}
```

- [ ] **Step 3: Add Android refresh failure clears staged test**

Add:

```kotlin
@Test
fun `refresh failure handler clears staged refresh sessions`() = runTest {
    val userCore = UserCore()
    userCore.update(token = Token("expired", Instant.now().minusSeconds(60)))
    val coordinator = AppAuthSessionCoordinator(userCore = userCore) {
        jwt("staged-token")
    }
    val loaded = coordinator.loadRefreshedSession()
    assertEquals(1, coordinator.stagedLoadedSessionCountForTesting())

    coordinator.handleRefreshFailure()

    assertEquals(0, coordinator.stagedLoadedSessionCountForTesting())
    assertFailsWith<AppAuthSessionCoordinatorError.StaleRefreshCommit> {
        coordinator.commitRefreshedSession(loaded)
    }
}
```

- [ ] **Step 4: Add Android close clears staged count assertion**

In `close makes staged refresh sessions stale`, add:

```kotlin
assertEquals(1, coordinator.stagedLoadedSessionCountForTesting())
```

before `coordinator.close()`, and add:

```kotlin
assertEquals(0, coordinator.stagedLoadedSessionCountForTesting())
```

after `coordinator.close()`.

- [ ] **Step 5: Run Android app test and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

Expected before implementation: FAIL because `discardLoadedSession` is missing or cap behavior still exists.

- [ ] **Step 6: Implement Android app discard and remove cap**

In callback construction:

```kotlin
discardLoadedSession = { result ->
    coordinator.get()?.discardLoadedSession(result)
},
```

Replace the coroutine mutex with a small synchronous lock so `close()` can clear staged entries without production `runBlocking`:

```kotlin
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
```

Remove:

```kotlin
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
```

Change the field:

```kotlin
private val lock = ReentrantLock()
```

Remove the call:

```kotlin
purgeStagedLoadedSessionsIfNeeded()
```

Delete `purgeStagedLoadedSessionsIfNeeded()` and delete:

```kotlin
private companion object {
    const val MaxStagedLoadedSessionCount = 8
}
```

Add:

```kotlin
override suspend fun discardLoadedSession(result: AuthSessionRefreshResult) {
    lock.withLock {
        result.refreshID?.let { stagedLoadedSessions.remove(it) }
    }
}
```

Update `handleRefreshFailure()`:

```kotlin
override suspend fun handleRefreshFailure() {
    lock.withLock {
        stagedLoadedSessions.clear()
    }
    userCore.clearSession()
    userCore.setLoginVC()
}
```

Update staged access helpers to use `lock.withLock`:

```kotlin
private fun stageLoadedSession(token: Token): Long {
    return lock.withLock {
        if (closed.get()) {
            throw CancellationException()
        }
        nextRefreshID += 1
        val refreshID = nextRefreshID
        stagedLoadedSessions[refreshID] = token
        refreshID
    }
}

override suspend fun commitRefreshedSession(result: AuthSessionRefreshResult) {
    val token = lock.withLock {
        if (closed.get()) {
            throw AppAuthSessionCoordinatorError.StaleRefreshCommit()
        }
        val refreshID = result.refreshID ?: throw AppAuthSessionCoordinatorError.StaleRefreshCommit()
        stagedLoadedSessions.remove(refreshID) ?: throw AppAuthSessionCoordinatorError.StaleRefreshCommit()
    }

    userCore.update(token)
}
```

Update `stagedLoadedSessionCountForTesting()`:

```kotlin
internal suspend fun stagedLoadedSessionCountForTesting(): Int {
    return lock.withLock { stagedLoadedSessions.size }
}
```

Update `close()` to clear staged sessions synchronously without `runBlocking`:

```kotlin
override fun close() {
    if (!closed.compareAndSet(false, true)) {
        return
    }
    coordinatedSession.close()
    lock.withLock {
        stagedLoadedSessions.clear()
    }
    closeOwnedResources()
}
```

In `closeAndDrain()`, replace the staged clear mutex block with:

```kotlin
lock.withLock {
    stagedLoadedSessions.clear()
}
```

- [ ] **Step 7: Run Android app test and verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

Expected: PASS.

- [ ] **Step 8: Commit Android app slice**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
git status --short
git add mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt \
        mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt \
        mavio-network
git commit -m "feat: discard android staged refresh sessions"
```

Expected: commit includes only Android app files and the Android network gitlink when Task 4 created a submodule commit.

## Task 6: Cross-Platform Verification

**Files:**
- Modify issue status files from Task 1 only after verification results are known.

- [ ] **Step 1: Run iOS network verification**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Expected: PASS.

- [ ] **Step 2: Run iOS app verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests
```

Expected: PASS, or record the exact scheme/simulator limitation.

- [ ] **Step 3: Run Android network verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: PASS.

- [ ] **Step 4: Run Android app verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
PATH="$JAVA_HOME/bin:$PATH" \
./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest
```

Expected: PASS.

- [ ] **Step 5: Confirm cap fallback is gone**

Run:

```bash
rg -n "maxStagedLoadedSessionCount|MaxStagedLoadedSessionCount|purgeStagedLoadedSessionsIfNeeded|staged refresh sessions are capped|BoundsAbandonedStagedRefreshes" \
  /Users/leoqin/Developer/Mavio/mavio_ios/Mavio \
  /Users/leoqin/Developer/Mavio/mavio_ios/MavioTests \
  /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking
```

Expected: no matches.

- [ ] **Step 6: Confirm unrelated dirty files are not staged**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
```

Expected: only files from this plan are staged or committed; pre-existing unrelated files may remain unstaged.

- [ ] **Step 7: Update issue statuses**

For each issue created in Task 1 whose acceptance criteria passed, change:

```markdown
Status: ready-for-agent
```

to:

```markdown
Status: complete
```

Add a short completion note:

```markdown
## Completion notes

Implemented in the auth refresh pre-commit discard batch. Focused verification passed:

- iOS network: `<result>`
- iOS app: `<result or exact limitation>`
- Android network: `<result>`
- Android app: `<result>`
```

- [ ] **Step 8: Commit verification notes**

Run from `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
git add docs/superpowers/issues/2026-06-30-auth-refresh-precommit-discard-*.md
git commit -m "docs: close auth refresh discard issues"
```

Expected: commit includes only issue status updates.

## Self-Review

- Spec coverage: all design requirements map to tasks: API restoration, coordinator pre-commit discard, app exact staged removal, cap removal, failure/close clearing, single-flight preservation, and focused verification.
- Red-flag scan: task steps are concrete, include runnable commands, and avoid empty "add tests" language.
- Type consistency: iOS uses `discardLoadedSession(_ result: AuthSessionRefreshResult) async`; Android uses `suspend fun discardLoadedSession(result: AuthSessionRefreshResult)`.
- Scope check: no refresh endpoint, 401 replay, transport retry, timeout, logging, or form encoding behavior is included.
