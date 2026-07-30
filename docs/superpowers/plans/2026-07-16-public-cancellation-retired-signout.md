# Public Cancellation And Retired Sign-Out Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make pre-existing caller cancellation beat closed-client validation at public send/refresh admission, and add the approved single post-transport cancellation checkpoint for retired sign-out on iOS and Android.

**Architecture:** Keep every public signature and the consume-first retired-session authorization unchanged. Add one native caller-cancellation check at each public request entry, capture the retired sign-out transport outcome, check cancellation once, then synchronously publish the captured outcome; a test-only post-checkpoint hook proves later cancellation cannot rewrite it.

**Tech Stack:** Swift 6 concurrency/XCTest/SwiftPM, Kotlin/JVM 17/kotlinx-coroutines 1.9.0/JUnit 5/Gradle, existing `NetworkSession` and `NetworkTransport` abstractions.

## Global Constraints

- Implement against the approved design at `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`.
- Fixed baselines: iOS root `c07695a75db5925a85db5ca12f75bfab4e1c0113`; iOS package `f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71`; Android root `3df06eb34284edc5d7b960b012d6958cac7b67ba`; Android network repository `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8`.
- Do not change a public method signature, DTO, endpoint, retry policy, response-body policy, epoch contract, or local sign-out rollback behavior.
- Retired sign-out order is binding: consume authorization; tokenless return; pre-existing cancellation; closed-client validation; transport; capture result; cancellation checkpoint; committed outcome publication.
- Android JVM-fatal failure remains dominant over cancellation. Ordinary transport/HTTP failure remains subordinate until the checkpoint and exact after it.
- Do not add response-body draining, retries, dependencies, fixtures, wall-clock delays, or app-level test hooks.
- The 18 pre-existing modified iOS issue/plan documents are user-owned. Do not modify, stage, reformat, or revert them.
- Update every required-test inventory and exact mirror in the same implementation task as its sentinel.

**Integrated registry counts:** Android Task 2 executes in Auth/Close P2 before
transport/upload work, moving the network
count from `100` to `104`; Android Task 4 later moves `111` to `113`.
- Every behavior task uses a compiling behavioral RED, GREEN, an explicit
  REFACTOR-or-no-refactor decision, and focused/neighbor reruns.
- At every package/network boundary use nested explicit-path commit ->
  independent nested review -> parent registry/gitlink or gitlink-only commit ->
  independent parent review. Validators and parent commits are serialized.
- iOS and Android RED/GREEN may overlap only in disjoint physical worktrees;
  integrated gates wait for both lanes to be committed and clean.
- Review artifact paths beginning `.superpowers/sdd/reviews/` are rooted at
  `/Users/leoqin/Developer/Mavio/mavio_ios`.

---

## Behavior Matrix

| Boundary | State at boundary | Required public outcome | Admitted work |
| --- | --- | --- | --- |
| `send` entry | caller cancelled, client closed | native cancellation | no epoch lease, auth, preparation, progress, or transport |
| explicit refresh entry | caller cancelled, client closed | native cancellation | no epoch lease, auth, or transport |
| retired sign-out entry, token-bearing | caller cancelled, client closed | consume once, then native cancellation | no preparation or transport |
| retired sign-out entry, tokenless | caller cancelled, client closed | success | no validation, preparation, or transport |
| retired sign-out transport resolved; caller now cancelled | accepted `204`, accepted `401`, rejected `503`, or ordinary transport failure | native cancellation | local retirement and authorization consumption remain durable |
| retired sign-out checkpoint passed; caller cancelled by post-checkpoint hook | accepted `204`, accepted `401`, rejected `503`, or ordinary transport failure | exact captured outcome | no later cancellation arbitration |
| retired sign-out transport produces an exact platform-fatal failure | cancellation visible before the recoverable-outcome checkpoint | exact fatal identity; checkpoint/hook not entered | fatal is not rewritten as cancellation |

## Exact File Map

### iOS package repository

Root: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`

- Modify `Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`:
  - Add caller cancellation before the first `ensureOpen()` in public `send` and `refreshTokenIfNeeded`.
  - Preserve consume-first/tokenless-first ordering in `sendRetiredSessionSignOut`.
  - Capture retired sign-out transport success/failure, perform one cancellation checkpoint, call the post-checkpoint test hook, then publish the captured outcome.
  - Add one internal task-local test hook; do not expose SPI/public API.
- Modify `Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`:
  - Strengthen the existing open-client pre-cancel send test to require zero lease acquisition.
  - Add closed-plus-pre-cancel send/refresh and retired-sign-out tests.
  - Add the pre-checkpoint/post-checkpoint resolved-outcome matrices.
  - Extend the existing retired-sign-out fake session with synchronous before-completion behavior and an optional exact ordinary failure.

### iOS root repository

Root: `/Users/leoqin/Developer/Mavio/mavio_ios`

- Modify `Scripts/run-network-unit-tests.sh`: add the six new exact SwiftPM filters under `ios_package_required_swift_test_filters`.
- Modify `Scripts/validate-network-ci-config.rb`: add the same six exact identities to `assert_ios_package_swift_test_guard_behavior`'s `required_filters` mirror.
- Advance the `Packages/MavioNetwork` gitlink after package commits.
- Do not modify `Mavio/Networking/NetworkClient.swift`, `Mavio/Networking/AppAuthSessionCoordinator.swift`, or `MavioTests/NetworkWiringTests.swift`; existing app sign-out tests are neighboring regression coverage only.

### Android network repository

Root: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- Modify `src/main/kotlin/com/mavio/network/core/NetworkClient.kt`:
  - Add caller `ensureActive()` before closed-client validation in public `send` and `refreshTokenIfNeeded`.
  - Capture retired sign-out transport outcome, rethrow JVM-fatal failure before cancellation arbitration, perform one caller checkpoint, invoke one internal test hook, then publish the captured outcome.
  - Add one `@JvmSynthetic internal` post-checkpoint test hook; no Java/Kotlin public API change.
- Modify `src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`:
  - Add the six exact parity regressions.
  - Extend the retired-sign-out fake transport with a synchronous before-completion action and an optional exact ordinary failure.
- Modify `build.gradle.kts`:
  - Add all six display names to the `com.mavio.network.NetworkRequestEpochLeaseTest` group in `requiredNetworkTests`.
- Modify `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`:
  - Add the same six names to `ExpectedRequiredTestGroups`.
  - Apply the controller boundaries `100 -> 104` in Task 2 and `111 -> 113` in
    Task 4.

### Android root repository

Root: `/Users/leoqin/Developer/Mavio/mavio_android`

- Advance only the `mavio-network` gitlink after the network repository commits.
- Do not modify `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`, `AppAuthSessionCoordinator.kt`, app tests, app required registries, workflows, or GitHub configuration.

## Preserved Method Signatures

### iOS

```swift
@_spi(SessionEpochFencing)
func sendRetiredSessionSignOut(
    _ authorization: RetiredSessionAuthorization
) async throws

func send<Response: Sendable>(
    _ endpoint: Endpoint<Response>,
    progress: (@Sendable (Double) -> Void)? = nil
) async throws -> Response

@discardableResult
func refreshTokenIfNeeded() async throws -> String
```

Add this member to the existing internal hook container; preserve every existing
member and do not redeclare the enum:

```swift
enum NetworkRequestEpochPipelineTesting {
    @TaskLocal
    static var afterRetiredSignOutCancellationCheckpointForTesting:
        (@Sendable () -> Void)?
}
```

### Android

```kotlin
suspend fun <Response> send(
    endpoint: Endpoint<Response>,
    progress: ((Double) -> Unit)? = null
): Response

@JvmSynthetic
suspend fun sendRetiredSessionSignOut(
    authorization: RetiredSessionAuthorization
)

suspend fun refreshTokenIfNeeded(): String
```

New internal-only hook:

Add this member beside the existing internal test hooks; preserve all existing
members and do not redeclare their container:

```kotlin
@JvmSynthetic
internal var afterRetiredSignOutCancellationCheckpointForTesting: () -> Unit = {}
```

## Exact Required Test Identities

### iOS SwiftPM

Keep and strengthen the already-required identity:

```text
NetworkRequestEpochLeaseTests/testPreCancelledSendDoesNotAdmitEpochOperationAuthOrTransport
```

Add these six identities to both iOS root registries:

```text
NetworkRequestEpochLeaseTests/testPreCancelledClosedClientSendThrowsCancellationBeforeAdmission
NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRefreshThrowsCancellationBeforeAdmission
NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation
NetworkRequestEpochLeaseTests/testPreCancelledClosedClientTokenlessRetiredSessionSignOutReturnsBeforeCancellationAndCloseChecks
NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationBeforeCheckpointWinsOverResolvedTransportOutcome
NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationAfterCheckpointPreservesResolvedTransportOutcome
```

### Android JUnit display names

Add these six names to both Android network registries:

```text
pre cancelled closed client send throws cancellation before admission()
pre cancelled closed client refresh throws cancellation before admission()
pre cancelled closed retired session sign out consumes authorization before cancellation()
pre cancelled closed tokenless retired session sign out returns before cancellation and close checks()
retired session sign out cancellation before checkpoint wins over resolved transport outcome()
retired session sign out cancellation after checkpoint preserves resolved transport outcome()
```

---

### Task 1: iOS Public Cancellation Precedence

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

**Interfaces:**
- Consumes: existing `NetworkClient.close()`, `RetiredSessionAuthorization.consume()`, `Task.checkCancellation()`, `EpochLeaseAuthSession`, `EpochLeaseAsyncGate`, and `RecordingRetiredSignOutNetworkSession`.
- Produces: caller-first admission for public send, explicit refresh, and token-bearing retired sign-out; tokenless retired sign-out still returns before cancellation/close checks.

- [ ] **Step 1: Write the failing iOS admission tests**

In `NetworkRequestEpochLeaseTests.swift`:

1. Change the final lease assertions in `testPreCancelledSendDoesNotAdmitEpochOperationAuthOrTransport` from `acquireCount == 1` and `finishCount == 1` to both `0`.
2. Add `testPreCancelledClosedClientSendThrowsCancellationBeforeAdmission`. Use a start `EpochLeaseAsyncGate`; close the client; create a task blocked on the gate; cancel it before opening the gate; call `send` with a progress recorder; assert `CancellationError`, zero lease/auth/device-info/progress/transport counts.
3. Add `testPreCancelledClosedClientRefreshThrowsCancellationBeforeAdmission` with the same gate order; assert `CancellationError`, `acquireCount == 0`, token-access count `0`, and transport count `0`.
4. Add `testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation`. Close the first client, pre-cancel the gated caller, assert `CancellationError` and zero requests, then pass the same authorization to a second open client and assert zero requests there too.
5. Add `testPreCancelledClosedClientTokenlessRetiredSessionSignOutReturnsBeforeCancellationAndCloseChecks`. Close the client, pre-cancel the gated caller, invoke a tokenless authorization, and use a same-task completion recorder to prove the call returned without error and without transport.

Add a test-only `EpochLeaseCountingDeviceInfoProvider: DeviceInfoProviding, @unchecked Sendable` whose four property getters increment a lock-protected count, and allow the existing `makeClient(authSession:networkSession:)` helper to accept `deviceInfo: any DeviceInfoProviding`. The closed/pre-cancel send assertion must observe count `0`.

Do not use `Task.sleep`, timeout-based negative assertions, URL loading, or the app facade.

- [ ] **Step 2: Run iOS RED tests**

From `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testPreCancelledSendDoesNotAdmitEpochOperationAuthOrTransport$'
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testPreCancelledClosedClientSendThrowsCancellationBeforeAdmission$'
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRefreshThrowsCancellationBeforeAdmission$'
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation$'
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testPreCancelledClosedClientTokenlessRetiredSessionSignOutReturnsBeforeCancellationAndCloseChecks$'
```

Expected: the existing open-client test fails because the lease is currently acquired once; closed send/refresh fail with `NetworkError.invalidRequest`; token-bearing retired sign-out fails with the closed-client error. The tokenless control passes.

- [ ] **Step 3: Implement the minimal iOS entry checks**

Use this exact ordering:

```diff
 func send<Response: Sendable>(
     _ endpoint: Endpoint<Response>,
     progress: (@Sendable (Double) -> Void)? = nil
 ) async throws -> Response {
     return try await withFreshAuthoritativeFailureArbiter {
+        try Task.checkCancellation()
         try self.ensureOpen()

 func sendRetiredSessionSignOut(_ authorization: RetiredSessionAuthorization) async throws {
     guard let token = authorization.consume(), !token.isEmpty else {
         return
     }
+    try Task.checkCancellation()
     try ensureOpen()

 func refreshTokenIfNeeded() async throws -> String {
     try await withFreshAuthoritativeFailureArbiter {
+        try Task.checkCancellation()
         try self.ensureOpen()
```

- [ ] **Step 4: Register and verify the iOS admission sentinels**

Add the four new Task 1 identities to `ios_package_required_swift_test_filters` and to the Ruby `required_filters` mirror. Keep the existing pre-cancel identity in both lists.

Run:

```bash
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/(testPreCancelledSendDoesNotAdmitEpochOperationAuthOrTransport|testPreCancelledClosedClientSendThrowsCancellationBeforeAdmission|testPreCancelledClosedClientRefreshThrowsCancellationBeforeAdmission|testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation|testPreCancelledClosedClientTokenlessRetiredSessionSignOutReturnsBeforeCancellationAndCloseChecks)$'
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testClosedClientRefreshFailsBeforeAcquiringLease$'
```

Expected: all selected tests pass; ordinary non-cancelled calls after close still report `NetworkError.invalidRequest`.

- [ ] **Step 5: Record the REFACTOR decision and rerun exact evidence**

Refactor only a bounded private admission helper if it reduces duplication while
preserving consume/tokenless/cancel/close order. Otherwise record
`no refactor needed`. Rerun Steps 2 and 4.

- [ ] **Step 6: Commit and independently review both iOS repositories**

Commit package files first, then root registry/gitlink files. Stage explicit paths only.

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift
git -C Packages/MavioNetwork commit -m 'fix: prioritize public caller cancellation'
```

Require `CLEAN` independent package review at
`.superpowers/sdd/reviews/public-cancellation-task-1-package.md`. Then:

```bash
git add Packages/MavioNetwork Scripts/run-network-unit-tests.sh Scripts/validate-network-ci-config.rb
git commit -m 'test: require iOS cancellation precedence regressions'
```

Require a different independent parent review at
`.superpowers/sdd/reviews/public-cancellation-task-1-parent.md`; it must prove
gitlink equality, exact `45 -> 49` package registry delta, and no other parent
path before Task 3 or another iOS package task starts.

---

### Task 2: Android Public Cancellation Precedence

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Advance: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` gitlink in Android root

**Interfaces:**
- Consumes: `currentCoroutineContext().ensureActive()`, `CoroutineStart.UNDISPATCHED`, `EpochLeaseAuthSession`, and `RecordingRetiredSignOutTransport`.
- Produces: Android parity with iOS entry ordering; no change to `NetworkError.InvalidRequest` for a non-cancelled closed caller.

- [ ] **Step 1: Write the failing Android admission tests**

Add the four Task 2 display names from the exact identity list. In each pre-cancelled coroutine, self-cancel with `currentCoroutineContext().job.cancel(CancellationException("pre-cancelled closed-client precedence"))`, catch the call inside that same coroutine, and record the observed result in `AtomicReference`; use `join()`, not `await()`, to avoid mistaking the cancelled `Deferred`'s await behavior for the method outcome.

For send, provide a progress counter and assert zero lease acquisition, auth access, progress, preparation, and transport. For refresh, assert zero lease/auth/transport. For token-bearing retired sign-out, retry the same authorization on an open client and assert it remains consumed. For tokenless retired sign-out, increment a same-coroutine return counter and assert it reaches `1` despite cancellation and close.

- [ ] **Step 2: Run Android RED tests**

From `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed client send throws cancellation before admission' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed client refresh throws cancellation before admission' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed retired session sign out consumes authorization before cancellation' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed tokenless retired session sign out returns before cancellation and close checks' \
  --rerun-tasks
```

Expected: send and refresh record `NetworkError.InvalidRequest` instead of `CancellationException`; token-bearing retired sign-out already passes as the Android ordering control; tokenless passes.

- [ ] **Step 3: Implement the minimal Android entry checks**

```diff
 suspend fun <Response> send(
     endpoint: Endpoint<Response>,
     progress: ((Double) -> Unit)? = null
 ): Response {
+    currentCoroutineContext().ensureActive()
     ensureOpen()

 suspend fun refreshTokenIfNeeded(): String {
+    currentCoroutineContext().ensureActive()
     ensureOpen()
```

Leave the current retired sign-out entry order unchanged because it already is `consume` -> tokenless return -> `ensureActive` -> `ensureOpen`.

- [ ] **Step 4: Register and verify the Android admission sentinels**

Add the four display names to `requiredNetworkTests` and
`ExpectedRequiredTestGroups`; raise `ExpectedRequiredIdentityCount` from `100`
to `104` at this Auth/Close P2 boundary.

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed client send throws cancellation before admission' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed client refresh throws cancellation before admission' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed retired session sign out consumes authorization before cancellation' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.pre cancelled closed tokenless retired session sign out returns before cancellation and close checks' \
  --tests 'com.mavio.network.NetworkPipelineTest.send after close fails before touching transport' \
  --tests 'com.mavio.network.NetworkPipelineTest.refresh token after close fails before touching auth session' \
  --rerun-tasks
```

Expected: all selected tests pass.

- [ ] **Step 5: Record the REFACTOR decision and rerun exact evidence**

Refactor only a bounded private admission helper if needed; otherwise record
`no refactor needed`. Rerun Steps 2 and 4.

- [ ] **Step 6: Commit and independently review nested then parent**

```bash
git -C mavio-network add src/main/kotlin/com/mavio/network/core/NetworkClient.kt src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt build.gradle.kts
git -C mavio-network commit -m 'fix: prioritize public caller cancellation'
```

Require `CLEAN` independent nested review at
`.superpowers/sdd/reviews/public-cancellation-task-2-nested.md`. Then:

```bash
git add mavio-network
git commit -m 'chore: advance Android cancellation precedence fix'
```

Require a different independent parent review at
`.superpowers/sdd/reviews/public-cancellation-task-2-parent.md`; it must prove
the gitlink equals the reviewed nested SHA and is the only parent path.

---

### Task 3: iOS Retired Sign-Out Post-Transport Checkpoint

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

**Interfaces:**
- Consumes: `NetworkSession.data(for:responseBodyLimit:) async throws -> (Data, HTTPURLResponse)` and `Result<(Data, HTTPURLResponse), Error>`.
- Produces: one post-transport caller checkpoint and the internal task-local post-checkpoint hook declared above.

- [ ] **Step 1: Write the iOS before-checkpoint behavioral RED matrix**

Add only
`testRetiredSessionSignOutCancellationBeforeCheckpointWinsOverResolvedTransportOutcome`
before changing production. It covers four resolved outcomes with assertion
labels:

```text
accepted response: HTTP 204
accepted unauthorized response: HTTP 401
rejected response: HTTP 503 with a known body
ordinary transport failure: one captured reference-identity test error
```

For the before-checkpoint test, extend the fake session so its synchronous `beforeCompletion` closure calls `withUnsafeCurrentTask { $0?.cancel() }` immediately before returning/throwing. Assert `CancellationError` for all three outcomes, one request, and consumed authorization.

Test helper signatures:

```swift
private final class RecordingRetiredSignOutNetworkSession: NetworkSession, @unchecked Sendable {
    init(
        statusCode: Int,
        body: Data = Data(),
        failure: (any Error)? = nil,
        beforeCompletion: @escaping @Sendable () -> Void = {}
    )
}

private final class RetiredSignOutOrdinaryError: Error, @unchecked Sendable {}
```

- [ ] **Step 2: Run the compiling iOS checkpoint RED**

```bash
swift test --package-path Packages/MavioNetwork --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testRetiredSessionSignOutCancellationBeforeCheckpointWinsOverResolvedTransportOutcome$'
```

Expected: the matrix reports `204`, accepted `401`, `503`, and ordinary outcomes
instead of cancellation. Compilation, discovery, or missing-hook failure is not
valid RED evidence.

- [ ] **Step 3: Implement the exact iOS checkpoint**

Replace direct transport publication with this shape:

```swift
let transportResult: Result<(Data, HTTPURLResponse), Error>
do {
    transportResult = .success(try await networkSession.data(
        for: prepared.urlRequest,
        responseBodyLimit: prepared.responseBodyLimit
    ))
} catch {
    transportResult = .failure(error)
}

try Task.checkCancellation()
NetworkRequestEpochPipelineTesting
    .afterRetiredSignOutCancellationCheckpointForTesting?()

let (data, response) = try transportResult.get()
guard acceptedStatusCodes.contains(response.statusCode) else {
    throw NetworkError.fromHTTPFailure(statusCode: response.statusCode, data: data)
}
```

There must be no cancellation check after the hook or after `transportResult.get()`.

In the same GREEN step, add the inverse control
`testRetiredSessionSignOutCancellationAfterCheckpointPreservesResolvedTransportOutcome`
now that the additive hook exists. Cover the same `204`/`401`/`503`/ordinary
matrix, cancel from the hook, and assert exact accepted completion, exact HTTP
failure status/body, and ordinary error identity. This inverse control is not
counted as RED.

- [ ] **Step 4: Register and verify the iOS checkpoint sentinels**

Add the two Task 3 identities to both iOS root registries.

Run:

```bash
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/(testRetiredSessionSignOutCancellationBeforeCheckpointWinsOverResolvedTransportOutcome|testRetiredSessionSignOutCancellationAfterCheckpointPreservesResolvedTransportOutcome|testRetiredSessionSignOutAuthorizationSendsExactTokenOnce|testRetiredSessionSignOutTreatsUnauthorizedAsCompletion|testRetiredSessionSignOutWithoutTokenSkipsTransport|testRetiredSessionSignOutAcceptsOversizedKnownLengthSuccessBody|testRetiredSessionSignOutAcceptsOversizedKnownLengthUnauthorizedBody|testRetiredSessionSignOutAcceptsOversizedStreamingSuccessBody|testRetiredSessionSignOutAcceptsOversizedStreamingUnauthorizedBody)$'
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests\.NetworkRequestEpochLeaseTests/testPreCancelledClosedClientRetiredSessionSignOutConsumesAuthorizationBeforeCancellation$'
```

Expected: the new matrices and all existing exact-token, 401, tokenless, and oversized-body retired-sign-out controls pass.

- [ ] **Step 5: Record the REFACTOR decision and rerun exact evidence**

Refactor only a bounded private outcome-publication helper if it preserves fatal
classification, one checkpoint, and no later cancellation check. Otherwise
record `no refactor needed`. Rerun Steps 2 and 4.

- [ ] **Step 6: Commit and independently review package then parent**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift
git -C Packages/MavioNetwork commit -m 'fix: commit retired sign-out after cancellation checkpoint'
```

Require `CLEAN` independent package review at
`.superpowers/sdd/reviews/public-cancellation-task-3-package.md`. Then:

```bash
git add Packages/MavioNetwork Scripts/run-network-unit-tests.sh Scripts/validate-network-ci-config.rb
git commit -m 'test: require iOS retired sign-out checkpoint'
```

Require a different independent parent review at
`.superpowers/sdd/reviews/public-cancellation-task-3-parent.md`; prove gitlink
equality and exact package registry movement `49 -> 51`.

---

### Task 4: Android Retired Sign-Out Post-Transport Checkpoint

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Advance: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` gitlink in Android root

**Interfaces:**
- Consumes: `NetworkTransport.execute(request, progress): CollectedHttpResponse`, `Result<CollectedHttpResponse>`, `fatalErrorOrNull()`, and `currentCoroutineContext().ensureActive()`.
- Produces: one Android checkpoint with JVM-fatal dominance and the internal post-checkpoint hook declared above.

- [ ] **Step 1: Write the Android before-checkpoint behavioral RED matrix**

Add only `retired session sign out cancellation before checkpoint wins over resolved transport outcome` before production changes. Cover `204`, accepted `401`, `503` with known bytes, and a reference-identity `RetiredSignOutOrdinaryException`.

In the same test identity add an exact `AssertionError` transport case. Cancel
before throwing it and assert the same fatal object escapes while a checkpoint
hook counter remains zero. This is the fatal-dominant policy control; it does
not expect cancellation.

For pre-checkpoint cancellation, make the fake transport cancel `currentCoroutineContext().job` immediately before returning/throwing; record the call's result inside the same coroutine and join it.

Test helper signatures:

```kotlin
private class RecordingRetiredSignOutTransport(
    private val statusCode: Int,
    private val bodyBytes: ByteArray = ByteArray(0),
    private val failure: Throwable? = null,
    private val beforeCompletion: suspend () -> Unit = {}
) : NetworkTransport

private class RetiredSignOutOrdinaryException : Exception()
```

- [ ] **Step 2: Run the compiling Android checkpoint RED**

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out cancellation before checkpoint wins over resolved transport outcome' \
  --rerun-tasks
```

Expected: the pre-checkpoint matrix records `204`, accepted `401`, `503`, and
ordinary outcomes instead of cancellation. Compilation, discovery, or missing
hook is invalid RED evidence.

- [ ] **Step 3: Implement the exact Android checkpoint**

```kotlin
val transportOutcome = runCatching {
    transport.execute(prepared, progress = null)
}
transportOutcome.exceptionOrNull()?.fatalErrorOrNull()?.let { fatal ->
    throw fatal
}
currentCoroutineContext().ensureActive()
afterRetiredSignOutCancellationCheckpointForTesting()

val response = transportOutcome.getOrThrow()
if (response.statusCode in acceptedStatusCodes) {
    return
}
throw EndpointFailureClassifier().failure(
    destination = endpoint.destination,
    statusCode = response.statusCode,
    body = response.bodyBytes,
    originalByteCount = response.observedByteCount,
    backendErrorSummary = response.backendErrorSummary
)
```

There must be no `ensureActive()` after the hook or after `getOrThrow()`. Keep the fatal extraction before caller cancellation so JVM-fatal identity remains dominant.

In the same GREEN step add the inverse control
`retired session sign out cancellation after checkpoint preserves resolved transport outcome`.
Cover the same four outcomes, cancel the captured caller `Job` from the additive
hook, and assert exact accepted completion, HTTP status/body, and ordinary
exception identity. Also repeat the exact `AssertionError` case and assert the
hook is never entered because fatal extraction precedes the checkpoint. This
inverse control is not counted as RED.

- [ ] **Step 4: Register and verify the Android checkpoint sentinels**

Add the two display names to both exact registries and raise
`ExpectedRequiredIdentityCount` from the intermediate `111` to `113`.

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out cancellation before checkpoint wins over resolved transport outcome' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out cancellation after checkpoint preserves resolved transport outcome' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out authorization sends exact token once' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out treats unauthorized as completion' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out without token skips transport' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out accepts oversized known length success body' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out accepts oversized known length unauthorized body' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out accepts oversized streaming success body' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.retired session sign out accepts oversized streaming unauthorized body' \
  --rerun-tasks
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:requiredNetworkTests --rerun-tasks
```

Expected: all retired-sign-out tests pass; `requiredNetworkTests` executes all
`113` exact identities and does not report `NO-SOURCE` or missing execution.

- [ ] **Step 5: Record the REFACTOR decision and rerun exact evidence**

Refactor only a bounded private outcome helper if fatal dominance, one
checkpoint, and no later `ensureActive()` remain obvious. Otherwise record
`no refactor needed`. Rerun Steps 2 and 4.

- [ ] **Step 6: Commit and independently review nested then parent**

```bash
git -C mavio-network add src/main/kotlin/com/mavio/network/core/NetworkClient.kt src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt build.gradle.kts
git -C mavio-network commit -m 'fix: commit retired sign-out after cancellation checkpoint'
```

Require `CLEAN` independent nested review at
`.superpowers/sdd/reviews/public-cancellation-task-4-nested.md`. Then:

```bash
git add mavio-network
git commit -m 'chore: advance Android retired sign-out checkpoint'
```

Require a different independent parent review at
`.superpowers/sdd/reviews/public-cancellation-task-4-parent.md`; prove the
gitlink equals the reviewed nested SHA and is the only parent path.

---

### Task 5: Parity, Governance, And Neighboring Regression Gates

**Files:**
- Verify only: all files above plus existing app sign-out callers/tests.
- Do not create fixture, workflow, app production, or app registry changes.

**Interfaces:**
- Consumes: final iOS/Android commits and exact required registries.
- Produces: evidence that cancellation/result precedence is identical while platform-native error types remain idiomatic.

- [ ] **Step 1: Verify exact registry mirrors**

From iOS root after both roots and both nested repositories are clean:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: `network CI configuration ok`. If the validator reports user-owned dirty docs, confirm those paths remain outside `IOS_NETWORK_DIRTY_PATHS`; do not clean or stage them.

- [ ] **Step 2: Run full package/module suites**

```bash
swift test --package-path Packages/MavioNetwork
```

From Android root:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-network:requiredNetworkTests :mavio-network:check --rerun-tasks
```

Expected: all tasks pass; required Android tests execute rather than `NO-SOURCE`.

- [ ] **Step 3: Run existing app-level neighboring controls**

iOS package behavior is called by `MavioAPIClient.signOut(using:coordinator:)`; run the existing app suite without editing it:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  -only-testing:MavioTests/NetworkWiringTests \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO
```

Android app behavior is called by `MavioAPIClient.signOut(client, coordinator)`; run its existing suite without app changes:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out clears matching local session and marks login required' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out treats unauthorized as already invalidated and clears local session' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out preserves newer session when local generation changes before response' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out sends retired A token and preserves newer B login' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out without token skips server request' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.pre cancelled token sign out skips transport and preserves later B login' \
  --rerun-tasks
```

Expected: local retirement remains durable, tokenless sign-out remains successful, retired A token is sent once, and newer B login remains intact.

- [ ] **Step 4: Run the local cross-platform unit gate**

From iOS root:

```bash
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android ./Scripts/run-network-unit-tests.sh
```

Expected: iOS package required filters, iOS app network wiring tests, and Android local unit/check gates pass. Report unavailable simulator/JDK/environment prerequisites explicitly; do not represent a skipped phase as passing.

- [ ] **Step 5: Inspect final repository state**

```bash
git status --short
git -C Packages/MavioNetwork status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
```

Expected: both nested repositories are clean; Android root is clean; iOS root shows only user-owned documentation changes that predated implementation, including the 18 fixed-baseline modified issue/plan files. Do not remove newly added user-owned documentation to force an exact count. No tracked plan/report file is added by this planning task.

## Review Checklist

- Public send and refresh check caller cancellation before close on both platforms.
- iOS retired sign-out now matches Android consume/tokenless/cancel/close admission order.
- Retired sign-out captures both transport success and transport throw before its single checkpoint.
- Android extracts JVM-fatal failure before caller cancellation arbitration.
- The post-checkpoint hook is invoked after the check and before outcome publication, with no later cancellation check.
- Accepted 2xx and 401 behavior, oversized accepted bodies, no retry, and one-shot token consumption remain unchanged.
- Ordinary non-cancelled calls after close still return the existing closed-client invalid-request error.
- No auth, lease, preparation, progress, or transport work is admitted by the pre-cancelled public entry tests.
- All six new identities are present in each platform's required registry and exact mirror; this plan's final Android boundary is `113`.
- No app production file, fixture, workflow, dependency, public API, or user-owned dirty document changed.
