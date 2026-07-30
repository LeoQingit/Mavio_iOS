# Network Session Epoch Fencing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bind every production network request to its originating app-session epoch so account changes cancel and fence stale retries, refreshes, uploads, state writes, and result delivery on iOS and Android.

**Architecture:** Each app composition owns one lock-backed `SessionEpochController`. Core clients acquire an optional internal/SPI lease from production auth, propagate the admitted epoch through nested refresh work, register native Task/Job cancellation, and validate the lease at every side-effect boundary. Session generation remains the token-version fence; refresh advances generation inside one epoch, while login, account switch, terminal invalidation, and sign-out retire the epoch and rotate the refresh scope.

**Tech Stack:** Swift 6 concurrency and XCTest/Swift Testing; Kotlin coroutines, OkHttp, JUnit; existing Mavio network fixture/checksum gates; no new dependencies.

## Global Constraints

- No new public app-facing network API and no new requirements on public `AuthSessionRefreshing` integrations.
- Do not change Android `AuthSessionAccessContext` constructor, `copy`, destructuring, or JVM-visible shape.
- Custom/core-only auth without the optional epoch SPI keeps its existing generation-only behavior.
- `sessionEpoch` is distinct from `sessionGeneration`; ordinary token refresh advances only generation.
- Every production client request, including login/bootstrap and external GCS/Gemini uploads, acquires a lease; retired-session sign-out is the only bypass.
- Requests admitted during `transitioning` fail immediately with native cancellation and are never queued.
- Retirement requests cancellation without waiting for drain; lease validation is the authoritative fence.
- Nested refresh work inherits the originating epoch and must not reacquire the controller's current epoch.
- Epoch mismatch wins over stale success and ordinary request errors, but Android fatal `Error` values retain their existing escape semantics.
- Login/account switch clears the old local session before opening the next epoch; failed login does not restore it.
- Sign-out clears locally first, sends the retired token at most once, performs no retry/refresh/401 replay, accepts 2xx or 401, and never rolls local state back.
- Sign-out with no retired token skips the server request and completes local logout.
- Preserve the accepted non-scope decisions: no URL/host/path/baseURL hardening, GitHub work, TLS pinning policy change, Gemini memory cap, or retained HTTP error-body change.
- Use one behavior test followed by the minimum implementation for each RED-GREEN cycle; do not batch all tests before implementation.

---

### Task 1: Admit And Retire Epoch-Bound Requests

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/RequestEpochFencing.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Create: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`
- Create: `Mavio/Networking/SessionEpochController.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Create: `mavio-network/src/main/kotlin/com/mavio/network/core/RequestEpoch.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Create: `mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`
- Create: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/SessionEpochController.kt`
- Create: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/SessionEpochControllerTest.kt`

**Interfaces:**
- Consumes: Existing optional `authSession` composition and native Swift Task/Kotlin Job cancellation.
- Produces: iOS `NetworkSessionEpoch`, `NetworkRequestEpochLease`, `NetworkRequestEpochLeaseProviding`; Android `NetworkRequestEpochLease`, `NetworkRequestEpochLeaseProvider`, `NetworkRequestEpoch`; one app `SessionEpochController` per platform.

- [ ] **Step 1: Write the first failing controller tests**

Add one test per platform that opens epoch 0, acquires a lease, begins a transition, and observes native cancellation. Add a second cycle only after the first is green: acquisition while transitioning throws cancellation, `open(transition)` admits epoch 1, and stale transition tokens cannot reopen an older epoch. Test late cancellation-handle/Job registration and idempotent `finish()` through the controller's internal `activeLeaseCountForTesting` accessor.

```swift
func testBeginTransitionRetiresLeaseAndClosesAdmission() throws {
    let controller = SessionEpochController()
    let lease = try controller.acquireNetworkRequestEpochLease()
    let transition = controller.beginTransition()
    XCTAssertThrowsError(try lease.checkActive()) { XCTAssertTrue($0 is CancellationError) }
    XCTAssertThrowsError(try controller.acquireNetworkRequestEpochLease()) { XCTAssertTrue($0 is CancellationError) }
    XCTAssertTrue(controller.open(transition))
    XCTAssertEqual(try controller.acquireNetworkRequestEpochLease().epoch.rawValue, 1)
}
```

```kotlin
@Test fun beginTransitionRetiresLeaseAndClosesAdmission() {
    val controller = SessionEpochController()
    val lease = controller.acquireRequestEpochLease()
    val transition = controller.beginTransition()
    assertFailsWith<CancellationException> { lease.ensureActive() }
    assertFailsWith<CancellationException> { controller.acquireRequestEpochLease() }
    assertTrue(controller.open(transition))
    assertEquals(1L, controller.acquireRequestEpochLease().epoch)
}
```

- [ ] **Step 2: Run the controller tests and verify RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination "${MAVIO_IOS_TEST_DESTINATION:?set destination}" -only-testing:MavioTests/NetworkWiringTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.SessionEpochControllerTest'
```

Expected: compilation fails because `SessionEpochController` and lease interfaces do not exist.

- [ ] **Step 3: Implement the minimal native controllers and optional core SPI**

Use `NSLock`/`ReentrantLock` around `open(epoch)` versus `transitioning(nextEpoch)` and a registry of leases. Detach leases under lock, then invoke cancellation outside the lock. A retired lease remembers retirement so a cancellation action or Job registered later is cancelled immediately. `finish()` is idempotent and removes all strong callback/Task/Job/controller references.

```swift
@_spi(SessionEpochFencing) public struct NetworkSessionEpoch: Hashable, Sendable {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
}

@_spi(SessionEpochFencing) public protocol NetworkRequestEpochLease: AnyObject, Sendable {
    var epoch: NetworkSessionEpoch { get }
    func checkActive() throws
    func installCancellation(_ action: @escaping @Sendable () -> Void)
    func finish()
}

@_spi(SessionEpochFencing) public protocol NetworkRequestEpochLeaseProviding: Sendable {
    func acquireNetworkRequestEpochLease() throws -> any NetworkRequestEpochLease
}
```

```kotlin
@MavioNetworkInternalApi interface NetworkRequestEpochLeaseProvider {
    @JvmSynthetic fun acquireRequestEpochLease(): NetworkRequestEpochLease
}

@MavioNetworkInternalApi interface NetworkRequestEpochLease {
    @get:JvmSynthetic val epoch: Long
    @JvmSynthetic fun register(job: Job)
    @JvmSynthetic fun ensureActive()
    @JvmSynthetic fun finish()
}
```

- [ ] **Step 4: Bind the core send entry points and verify GREEN**

iOS `send` and `refreshTokenIfNeeded` acquire an optional lease by casting `authSession`; run pipeline work in a child Task behind a one-shot start latch so retirement cannot beat cancellation-handle installation. Android wraps both methods in `coroutineScope`, registers the current Job, installs the epoch in coroutine context, and finishes in `finally`. If nested work already carries an epoch, inherit it rather than acquiring a current lease. Preserve the old direct path when the auth object does not implement the SPI.

Run the commands from Step 2 plus:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkRequestEpochLeaseTests
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkRequestEpochLeaseTest'
```

Expected: all focused tests pass, including success/failure/caller-cancel/epoch-cancel registry cleanup.

- [ ] **Step 5: Commit Task 1 in nested repos first, then roots**

```bash
git -C Packages/MavioNetwork add -A && git -C Packages/MavioNetwork commit -m "feat: add request epoch lease spine"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "feat: add request epoch lease spine"
git -C /Users/leoqin/Developer/Mavio/mavio_android add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "feat: own Android session epochs"
git add -A && git commit -m "feat: own iOS session epochs"
```

### Task 2: Fence Retry, Replay, Upload, And Result Delivery

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

**Interfaces:**
- Consumes: Task 1 lease and inherited request epoch.
- Produces: One `checkRequestEpoch`/`ensureRequestActive` path used at every network side-effect and result boundary.

- [ ] **Step 1: RED a 503 account-switch replay test on both platforms**

Drive one request to 503, retire its lease before retry, open the next epoch, and assert native cancellation, one transport attempt, and only the old authorization header. Then add one cycle each for transport failure and retry sleep. The test must fail against Task 1 because pipeline recursion is not yet fenced.

- [ ] **Step 2: Add only the retry-boundary fences and verify GREEN**

Pass the admitted lease into `EndpointPipeline`. Call the central fence before/after upload-file snapshot creation, at execute entry, before/after retry sleep, immediately before every recursive HTTP/transport retry, and before every transport call. Cancellation must be logged as cancellation and must not be wrapped as unauthorized/request-failed.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testEpochRetirement'
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*epoch*'
```

Expected: 503, transport-failure, and retry-sleep cases pass with exactly one old-epoch attempt.

- [ ] **Step 3: RED and GREEN stale result plus real transport/upload cancellation**

Add one non-cooperative injected transport/decoder that returns success after retirement; final delivery must throw cancellation. Add iOS blocking `URLProtocol` and Android `MockWebServer` tests proving retirement cancels a real transport. Add an external upload test that retires during the upload and confirms cancellation and existing resource cleanup. Fence after proactive refresh/preparation, after decode, before terminal progress, and immediately before return/throw. On Android, rethrow fatal `Error` before applying cancellation precedence.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testEpoch'
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.*epoch*' --tests 'com.mavio.network.NetworkPipelineTest.*epoch*'
```

Expected: old results are discarded; real calls and uploads cancel; lease count returns to zero.

- [ ] **Step 4: Commit Task 2 in nested repos and update root pointers**

```bash
git -C Packages/MavioNetwork add -A && git -C Packages/MavioNetwork commit -m "fix: fence stale iOS request attempts"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: fence stale Android request attempts"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-network && git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "build: advance Android epoch fencing core"
git add Packages/MavioNetwork && git commit -m "build: advance iOS epoch fencing core"
```

### Task 3: Keep Authentication Context Coherent Inside One Epoch

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

**Interfaces:**
- Consumes: Task 2 request fence.
- Produces: Internal failure-gate binding to `(epoch, generation)` without changing public auth-context constructors.

- [ ] **Step 1: RED cross-account 401 and proactive-fallback tests**

Add dual-platform tests for: A receives 401 then B opens before forced refresh; A proactive refresh fails then B opens before fallback; a late A terminal failure holds a stale gate while B is current. Assert no B token is sent for A, no A fallback is sent after retirement, and B is never cleared.

- [ ] **Step 2: Bind failure gates to epoch plus generation**

Replace generation-only production binding with one atomic internal session binding. Do not alter Android `AuthSessionAccessContext` data-class shape. Bind current-token contexts as well as refreshed contexts, and replace the entire internal context when token revalidation observes a different token; never carry the old gate forward. Remove production fallback to an unbound lookup of current generation.

```text
bindSessionIfUnset(epoch, generation)
updateSession(epoch, generation)
isBoundToSession(epoch, generation)
consumeSessionBindingIfMatches(epoch, generation)
invalidateSessionBinding()
```

- [ ] **Step 3: Fence proactive and forced refresh paths and verify GREEN**

Validate the inherited request epoch before fallback, before/after forced refresh, before replay, before failure reporting/cleanup, and after any returned auth context. `refreshTokenIfNeeded()` gets its own lease unless already nested in an admitted epoch. Android cancellation remains `CancellationException`; iOS remains `CancellationError`.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testEpoch'
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*epoch*'
```

Expected: all 401, proactive fallback, same-epoch refresh, and stale-gate tests pass; same-epoch token rotation still permits the original request.

- [ ] **Step 4: Commit Task 3 in nested repos and update pointers**

```bash
git -C Packages/MavioNetwork add -A && git -C Packages/MavioNetwork commit -m "fix: bind iOS auth context to request epoch"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "fix: bind Android auth context to request epoch"
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-network && git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "build: advance Android auth epoch core"
git add Packages/MavioNetwork && git commit -m "build: advance iOS auth epoch core"
```

### Task 4: Rotate Refresh Scope And Make App Session Transitions Atomic

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `Mavio/Domain/UserCore.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Test: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

**Interfaces:**
- Consumes: Task 3 epoch-bound auth gate and Task 1 controller.
- Produces: Existing `beginAuthSessionCommit()` and `commitAuthSession(...)` signatures with epoch-safe behavior; one fresh `CoordinatedAuthSession` per open epoch.

- [ ] **Step 1: RED login/account-switch and stale refresh lifecycle tests**

Through the existing app facade, start an old request/refresh, call `beginAuthSessionCommit`, and assert old token/user are cleared, login-required is true, old work cancels, and a failed login does not restore the account. Add one cycle each for stale refresh commit, discard, failure cleanup, and stale login commit. Assert ordinary same-epoch refresh changes generation without changing epoch.

- [ ] **Step 2: Add one atomic store retirement operation**

iOS and Android `UserCore` atomically capture the removed token, increment generation, clear token/user, and set login-required. Return the retired token plus resulting generation. Do not store epoch in `UserCore`.

```swift
struct RetiredUserSession: Sendable {
    let token: Token?
    let sessionGeneration: UInt64
}
```

```kotlin
internal data class RetiredUserSession(val token: Token?, val sessionGeneration: Long)
```

- [ ] **Step 3: Rotate per-epoch refresh scopes**

Make each refresh callback target capture its scope epoch. A transition closes only the old `CoordinatedAuthSession`, installs a fresh scope for the next epoch, then opens admission. The long-lived coordinator, refresh client, and session owner remain open. Staged load, commit, discard, and cleanup validate both captured epoch and generation. Run self-cancelling cleanup in an internal cancellation shield (`NonCancellable` on Android and an internal Swift cleanup Task that does not admit network work); final caller still observes cancellation.

- [ ] **Step 4: Wire login and terminal invalidation and verify GREEN**

`beginAuthSessionCommit()` performs begin-transition, store retirement, scope rotation, and open before returning the existing generation token. Terminal invalidation may begin a transition only when lease and gate match the currently open epoch/generation. Stale invalidation performs no state mutation.

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination "${MAVIO_IOS_TEST_DESTINATION:?set destination}" -only-testing:MavioTests/NetworkWiringTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.AppAuthSessionCoordinatorTest'
```

Expected: login/account-switch, commit/discard/cleanup, terminal invalidation, and scope-rotation tests pass with no old state writes.

- [ ] **Step 5: Commit Task 4 in both app roots**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "fix: rotate Android auth session epochs"
git add -A && git commit -m "fix: rotate iOS auth session epochs"
```

### Task 5: Sign Out With One-Shot Retired Authorization

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/RequestEpochFencing.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/RequestEpoch.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Test: `mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Test: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

**Interfaces:**
- Consumes: Task 4 atomic session retirement.
- Produces: Internal/SPI `RetiredSessionAuthorization` and fixed `sendRetiredSessionSignOut` path.

- [ ] **Step 1: RED sign-out race and policy tests**

Add tests for sign-out racing with same-session refresh and B login. Assert local logout completes before server response, refresh cannot restore the token, B login is not cleared, wire auth is exactly A's retired token, authorization consumes once, no token means no server call, 2xx/401 complete, and network/5xx returns failure without restoring local state. Record attempts to prove no transport retry, refresh, or 401 replay.

- [ ] **Step 2: Implement the opaque one-shot authorization and fixed send path**

Use a lock-protected optional token on iOS and `AtomicReference<String?>` on Android. Keep construction and consumption internal/SPI. The fixed endpoint is current-session sign-out only; it accepts an authorization object, not an arbitrary token. It performs one transport attempt with refresh/replay/retry disabled and treats 2xx/401 as completion.

- [ ] **Step 3: Reorder app sign-out and verify GREEN**

Begin transition, atomically retire local session, rotate/open the login-required epoch, then send once with retired authorization. If there is no token, return after local retirement. Never roll state back and never wait for old work to drain.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkRequestEpochLeaseTests
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination "${MAVIO_IOS_TEST_DESTINATION:?set destination}" -only-testing:MavioTests/NetworkWiringTests -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkRequestEpochLeaseTest'
./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest'
```

Expected: all sign-out policy and race tests pass with one old-token attempt at most.

- [ ] **Step 4: Commit Task 5 nested-first**

```bash
git -C Packages/MavioNetwork add -A && git -C Packages/MavioNetwork commit -m "feat: add retired iOS sign-out authorization"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "feat: add retired Android sign-out authorization"
git -C /Users/leoqin/Developer/Mavio/mavio_android add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "fix: make Android sign-out security first"
git add -A && git commit -m "fix: make iOS sign-out security first"
```

### Task 6: Lock Cross-Platform Contract And Run Full Gates

**Files:**
- Create: `NetworkContractFixtures/session-epoch.json`
- Create: `Packages/MavioNetwork/Tests/MavioNetworkTests/SessionEpochContractFixtureTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkContractFixtures.sha256`
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: `Scripts/validate-network-ci-config.rb`
- Create: `mavio-network/src/test/resources/NetworkContractFixtures/session-epoch.json`
- Create: `mavio-network/src/test/kotlin/com/mavio/network/SessionEpochContractFixtureTest.kt`
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoader.kt`
- Modify: `mavio-network/src/test/resources/NetworkContractFixtures.sha256`
- Modify: `mavio-network/build.gradle.kts`
- Modify: `mavio-app-networking/build.gradle.kts`
- Modify: `Scripts/validate-network-contract-fixture-mirror.sh`
- Modify: Android Gradle smoke-test required display-name lists that validate the two modules.

**Interfaces:**
- Consumes: Tasks 1-5 observable behavior.
- Produces: Byte-identical `session-epoch.json`, required-test registration, and full dual-platform gate evidence.

- [ ] **Step 1: Add one fixture case and verify RED on both consumers**

Start with `http-503-before-account-switch`, fixed enums, and expected attempt/auth/delivery/state counts. Add only the parser fields needed by that case. Run both fixture tests and confirm the new behavior is not yet registered in required maps.

- [ ] **Step 2: Incrementally add the remaining required cases**

For each case, add one JSON record, one platform assertion cycle, and re-run both consumers before adding the next: transport failure before retry; 401 before replay; proactive failure before fallback; same-epoch refresh; retry-sleep retirement; late non-cooperative success; transitioning admission; four lease completion paths; sign-out versus refresh; sign-out versus B login; stale 401/gate; refresh commit/discard/cleanup.

Use this fixed top-level shape and explicit enums; do not build a generic event interpreter:

```json
{
  "version": 1,
  "contractLayer": "session-epoch",
  "cases": []
}
```

- [ ] **Step 3: Update checksum, mirror, coverage, and required-test gates**

Copy the canonical fixture byte-for-byte to Android, regenerate both existing checksum manifests with their repository scripts, add the test display names to iOS runner/validator and Android required-test maps/smoke tests, and add the new controller/core files to existing coverage scopes. Do not touch dependency lockfiles or verification metadata.

- [ ] **Step 4: Run focused and full verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork
swift test --package-path Packages/MavioNetwork --sanitize=thread
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android Scripts/run-network-unit-tests.sh
```

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test :mavio-app-networking:test
./gradlew :mavio-network:check :mavio-app-networking:check
MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./Scripts/validate-network-contract-fixture-mirror.sh
```

Expected: every command exits 0; fixture mirror and checksums match; no test is skipped; iOS TSan reports no races; both lease registries drain to zero in deterministic tests.

- [ ] **Step 5: Commit Task 6 nested-first**

```bash
git -C Packages/MavioNetwork add -A && git -C Packages/MavioNetwork commit -m "test: lock iOS session epoch contract"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit -m "test: lock Android session epoch contract"
git -C /Users/leoqin/Developer/Mavio/mavio_android add -A && git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "test: require Android session epoch gates"
git add -A && git commit -m "test: require iOS session epoch gates"
```

## Final Review

- [ ] Generate one review package from the pre-Task-1 baseline through final HEAD for each of the four repositories.
- [ ] Dispatch independent runtime/concurrency reviewers for iOS core, iOS app, Android core, Android app, and one cross-platform parity reviewer.
- [ ] Fix every Critical/Important finding with a new RED-GREEN cycle and re-run the focused covering tests.
- [ ] Re-run both full gate command sets after review fixes.
- [ ] Confirm all four repositories are on `main`, `git status --short` is empty, nested pointers match their committed nested HEADs, and no push was performed.
