# Network Runtime Audit Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the one P1 and six P2 runtime contract defects confirmed by the 2026-07-14 dual-platform network audit.

**Architecture:** Preserve stable APIs and repair each violated contract at its existing ownership boundary. iOS and Android work proceeds independently where files do not overlap; Android accepted-status handling completes before upload-progress integration because both touch `EndpointPipeline.kt`.

**Tech Stack:** Swift 6 / XCTest / URLSession, Kotlin / coroutines-test / JUnit / OkHttp 4.12 / MockWebServer, local Markdown issue tracker.

## Global Constraints

- Follow strict RED-GREEN-REFACTOR: no production edit before the focused regression fails for the expected reason.
- Keep stable app-facing APIs unchanged; target-aware auth changes remain under existing integration SPI.
- Preserve the shared three-attempt retry budget, replay-safety gate, timeout accounting, cancellation precedence, and terminal progress contract.
- Accepted HTTP statuses use the endpoint response limit; unacceptable failures retain the 256 KiB diagnostic limit.
- Do not implement either downgraded P3 item or any deferred topic listed in the design spec.
- Do not revert, reset, clean, or stage unrelated dirty-worktree changes.
- Each task receives independent specification and code-quality review before it is marked complete.
- Run Android Gradle commands from `../mavio_android`; commit Android framework files inside the nested `mavio-network` repository.
- Commit iOS package files inside `Packages/MavioNetwork`; do not stage either parent repository's nested-repository pointer until Task 9.

---

### Task 1: Bind iOS Refresh Commit Authorization To Its Exact Target

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

**Interfaces:**
- Consumes: existing `TokenRefreshCommitAuthorization`, `AuthSessionRefreshLoading`, and `CoordinatedAuthSession` SPI.
- Produces: target-aware `authorizes(_:target:)`; the value-only overload remains source-compatible and returns `false`.

- [ ] **Step 1: Write the failing package regression**

Create two `CoordinatedAuthSession` instances whose independent refresh results both use ID `42`. Suspend session B inside its own authorized commit, close B, then invoke B's SPI commit from session A's commit callback. Assert B throws `CancellationError`, B's callback count stays one, and A still commits.

```swift
let foreignError = await foreignCommitError.value
XCTAssertTrue(foreignError is CancellationError)
XCTAssertEqual(sessionBCommitCount, 1)
XCTAssertEqual(sessionACommitCount, 1)
```

- [ ] **Step 2: Run the package regression and verify RED**

Run:
```bash
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests/testClosedSessionRejectsForeignSameIDCommitAuthorization
```

Expected: FAIL because B's commit callback is invoked twice or no cancellation is returned.

- [ ] **Step 3: Implement exact-target authorization**

Carry a non-retaining opaque identity for the originating session and require it in the new SPI overload. Use the target-aware check in the core close-state path; make the legacy overload fail closed.

```swift
public func authorizes(
    _ result: AuthSessionRefreshResult,
    target: AnyObject
) -> Bool {
    guard let refreshID, result.refreshID == refreshID else { return false }
    return authorizedTargetIdentity == ObjectIdentifier(target)
}

@available(*, deprecated, message: "Pass the exact receiving auth-session target.")
public func authorizes(_ result: AuthSessionRefreshResult) -> Bool { false }
```

Construct the authorization with the exact `authSession` object. `CoordinatedAuthSession.commitRefreshedSession` passes `self`; the app adapter validates against its current `coordinatedSession` before allowing staged commit.

- [ ] **Step 4: Add app-adapter behavior coverage**

Add a `NetworkWiringTests` case proving an authorization from a retired session cannot authorize the replacement session when IDs collide, while the existing close-authorized originating commit remains green.

- [ ] **Step 5: Run focused GREEN tests**

```bash
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
```

Expected: all selected tests pass.

- [ ] **Step 6: Commit only Task 1 files in their owning repositories**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift
git -C Packages/MavioNetwork commit -m "fix: bind iOS refresh commits to target session"
git add Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift
git commit -m "fix: bind app refresh commits to target session"
```

---

### Task 2: Preserve Accepted HTTP Response Bodies On iOS

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

**Interfaces:**
- Consumes: `Endpoint.acceptableStatusCodes` and existing URLSession response-body status policies.
- Produces: special body-limit sets that exclude every endpoint-accepted status.

- [ ] **Step 1: Write failing managed-session tests**

Use the existing URLProtocol/managed-session harness to return one accepted `503` carrying 307,200 bytes. Assert one request and the complete raw body. Add JSON whose closing syntax lies after byte 262,144 and assert decoding succeeds.

```swift
XCTAssertEqual(protocolRequestCount, 1)
XCTAssertEqual(rawData.count, 307_200)
XCTAssertEqual(decoded.marker, "complete")
```

- [ ] **Step 2: Verify RED**

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testAcceptedRetryableStatusUsesEndpointBodyLimit
```

Expected: FAIL with 262,144 returned bytes or a decoder error.

- [ ] **Step 3: Filter accepted statuses from special policies**

Apply the same filter to retry-exempt, terminal-auth, and diagnostic sets.

```swift
private func excludingAcceptable<Response: Sendable>(
    _ statusCodes: Set<Int>,
    for endpoint: Endpoint<Response>
) -> Set<Int> {
    statusCodes.filter { !endpoint.acceptableStatusCodes.contains($0) }
}
```

Unacceptable `401/429/503` behavior must remain unchanged.

- [ ] **Step 4: Run focused GREEN and existing retry/body-limit controls**

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: selected suite passes.

- [ ] **Step 5: Commit Task 2**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: preserve accepted iOS response bodies"
```

---

### Task 3: Make iOS Backend Summary Scanning Constant-Time Per Scalar

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/BackendErrorSummaryStreamScanner.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`

**Interfaces:**
- Consumes: existing 4,096-scalar field cap and streaming scanner API.
- Produces: O(1) capture-limit checks with unchanged decoded summary values.

- [ ] **Step 1: Add functional and source-contract regressions**

Feed long top-level keys, `code`, and `msg` values in fragmented UTF-8 chunks. Assert the same 4,096-scalar cap and decoded values. Add a source invariant that the `consumeStringScalar` body does not contain `stringBuffer.unicodeScalars.count`.

- [ ] **Step 2: Verify RED**

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkErrorBackendTests/testScannerHotPathTracksCapturedScalarCountIncrementally
```

Expected: FAIL because the repeated count remains in the hot path.

- [ ] **Step 3: Add incremental count state**

```swift
private var capturedScalarCount = 0

private mutating func appendCapturedScalar(_ scalar: Unicode.Scalar) {
    guard shouldCaptureString, capturedScalarCount < Self.maxFieldCharacters else { return }
    stringBuffer.unicodeScalars.append(scalar)
    capturedScalarCount += 1
}
```

Reset `capturedScalarCount` whenever a new JSON string starts and route all three append branches through the helper.

- [ ] **Step 4: Run GREEN tests**

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkErrorBackendTests
```

- [ ] **Step 5: Commit Task 3**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/BackendErrorSummaryStreamScanner.swift Tests/MavioNetworkTests/NetworkErrorBackendTests.swift
git -C Packages/MavioNetwork commit -m "perf: bound iOS backend scanner work"
```

---

### Task 4: Make Android Scoped Auth Close Preserve Sibling Scopes

**Files:**
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

**Interfaces:**
- Consumes: `CoordinatedAuthSession.scoped`, `TokenRefreshScope`, coordinator close/drain machinery.
- Produces: explicit `Owned`/`Borrowed` close mode and scope-specific initiate/drain operations.

- [ ] **Step 1: Add failing sibling-scope tests**

Construct sessions A and B over one coordinator. Close A through `close()` and `closeAndDrain()` in separate tests; assert B can still force-refresh. Preserve a control proving the public owned constructor globally closes its coordinator.

- [ ] **Step 2: Verify RED**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.*scoped session close keeps sibling scope open*'
```

Expected: FAIL with `CancellationException("Token refresh coordinator is closed.")` for B.

- [ ] **Step 3: Add explicit ownership and scope drain**

```kotlin
private enum class CoordinatorOwnership { Owned, Borrowed }

private fun closeOwnedOrScope() = when (coordinatorOwnership) {
    CoordinatorOwnership.Owned -> refreshCoordinator.close()
    CoordinatorOwnership.Borrowed -> refreshCoordinator.closeScope(refreshScope)
}
```

Add coordinator internals that atomically retire one scope, cancel its flight, and optionally await only that flight's cleanup. Do not set the coordinator-wide `closed` flag for a borrowed session. Make testing construction choose ownership explicitly.

- [ ] **Step 4: Run GREEN and close/drain controls**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'
```

- [ ] **Step 5: Commit Task 4 in the Android repositories**

```bash
git -C ../mavio_android/mavio-network add src/main/kotlin/com/mavio/network/auth/AuthSession.kt src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git -C ../mavio_android/mavio-network commit -m "fix: scope Android auth session close"
```

---

### Task 5: Fence Android Refresh Success After Cancellation Cleanup

**Blocked by:** Task 4, because both modify `TokenRefreshCoordinator.kt` and its tests.

**Files:**
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

**Interfaces:**
- Consumes: existing `beforeUnregisterWaiter` deterministic hook and public `refresh` API.
- Produces: a final caller cancellation check after non-cancellable cleanup.

- [ ] **Step 1: Write the failing cleanup-window regression**

Complete load and commit, block `beforeUnregisterWaiter`, cancel the caller, release cleanup, and assert code immediately after `refresh()` is never reached.

```kotlin
assertFailsWith<CancellationException> { request.await() }
assertFalse(didPublishSuccess.get())
assertEquals(1, loader.commitCount)
```

- [ ] **Step 2: Verify RED**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.*cancellation during successful waiter cleanup suppresses publication*'
```

Expected: FAIL because the request returns successfully.

- [ ] **Step 3: Add the publication fence**

After waiter and map cleanup, before returning the context from the public refresh boundary:

```kotlin
currentCoroutineContext().ensureActive()
return context
```

Do not roll back an already committed refresh result.

- [ ] **Step 4: Run GREEN and neighboring cancellation tests**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'
```

- [ ] **Step 5: Commit Task 5**

```bash
git -C ../mavio_android/mavio-network add src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt
git -C ../mavio_android/mavio-network commit -m "fix: fence Android refresh success publication"
```

---

### Task 6: Retry Android HTTP/1 Mid-Body Disconnects

**Files:**
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

**Interfaces:**
- Consumes: current replay gate, shared attempt budget, and native transport failure classifier.
- Produces: narrow recognition of OkHttp's fixed-length unexpected-EOF failure.

- [ ] **Step 1: Write a real transport regression**

Use MockWebServer to enqueue a fixed-length response that disconnects during its body, followed by a complete `200`. Send an automatic replayable GET and assert the second body and request count two. Add a non-replayable POST control that remains single-attempt.

- [ ] **Step 2: Verify RED**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*mid body disconnect retries replay safe get*'
```

Expected: FAIL after one request with `RequestFailed(ProtocolException)`.

- [ ] **Step 3: Add the narrow classifier**

```kotlin
if (error is ProtocolException &&
    error.message?.equals("unexpected end of stream", ignoreCase = true) == true
) {
    return true
}
```

Keep fatal, cancellation, unrelated protocol errors, and replay policy unchanged.

- [ ] **Step 4: Run GREEN and retry policy controls**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest'
```

- [ ] **Step 5: Commit Task 6**

```bash
git -C ../mavio_android/mavio-network add src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git -C ../mavio_android/mavio-network commit -m "fix: retry Android truncated HTTP bodies"
```

---

### Task 7: Preserve Accepted HTTP Response Bodies On Android

**Blocked by:** Task 6, because both add regressions to `NetworkPipelineTest.kt`.

**Files:**
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

**Interfaces:**
- Consumes: `Endpoint.acceptableStatusCodes` and `ResponseBodyLimitStatusPolicy`.
- Produces: special body-limit status sets with accepted statuses removed.

- [ ] **Step 1: Add failing MockWebServer tests**

Return an accepted `503` with 307,200 raw bytes and one JSON variant. Assert one request, complete bytes, and successful decode.

- [ ] **Step 2: Verify RED**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*accepted retryable status uses endpoint body limit*'
```

- [ ] **Step 3: Filter accepted statuses from all special sets**

```kotlin
private fun Set<Int>.excludingAccepted(endpoint: Endpoint<*>): Set<Int> =
    filterTo(linkedSetOf()) { !endpoint.acceptableStatusCodes.contains(it) }
```

Apply it to exempt, terminal, and diagnostic status sets. Preserve all unacceptable-status tests.

- [ ] **Step 4: Run GREEN**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest'
```

- [ ] **Step 5: Commit Task 7**

```bash
git -C ../mavio_android/mavio-network add src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git -C ../mavio_android/mavio-network commit -m "fix: preserve accepted Android response bodies"
```

---

### Task 8: Preserve Android Upload Progress Across Real Transport Retry

**Blocked by:** Task 7, because both modify `EndpointPipeline.kt`.

**Files:**
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/NetworkTransport.kt`
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `../mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `../mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

**Interfaces:**
- Consumes: `ManagedUploadProgressCallback`, `UploadProgressMailbox.awaitFailureCheckpoint`, and logical terminal progress emission.
- Produces: a non-destructive per-attempt quiescence checkpoint.

- [ ] **Step 1: Write the failing real-OkHttp retry regression**

On interceptor attempt one, consume the upload body and throw `SocketException("connection reset")`; attempt two returns `200`. Assert two attempts, monotonic values, and exactly one terminal `1.0`.

- [ ] **Step 2: Verify RED**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*real transport retry preserves logical upload progress*'
```

Expected: request succeeds but terminal progress is absent.

- [ ] **Step 3: Separate attempt checkpoint from logical disposal**

Rename or document the internal callback operation as attempt-scoped and delegate it to the existing non-destructive mailbox checkpoint:

```kotlin
override suspend fun awaitAttemptQuiescence(): Throwable? =
    mailbox?.awaitFailureCheckpoint()
```

Keep `discard`, `discardWithFailureFallback`, and terminal disposal destructive. Update OkHttp attempt cleanup to call only the non-destructive checkpoint before retry classification.

- [ ] **Step 4: Run progress cancellation/fatal controls and GREEN test**

```bash
./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest' --tests 'com.mavio.network.OkHttpTransportTest'
```

- [ ] **Step 5: Commit Task 8**

```bash
git -C ../mavio_android/mavio-network add src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt src/main/kotlin/com/mavio/network/session/NetworkTransport.kt src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt
git -C ../mavio_android/mavio-network commit -m "fix: keep Android upload progress alive across retry"
```

---

### Task 9: Integrate Contracts, Required Registries, And Full Verification

**Blocked by:** Tasks 1-8.

**Files:**
- Modify only if required by existing governance: `Scripts/run-network-unit-tests.sh`
- Modify only if required by existing governance: `mavio-network/build.gradle.kts`
- Modify only if a shared behavior row is added: dual-platform contract fixtures and manifests
- Update: the issue files created for Tasks 1-8

**Interfaces:**
- Consumes: all focused regressions and existing required-runtime registries.
- Produces: source-identical full-gate evidence and completed local issues.

- [ ] **Step 1: Register only independent runtime sentinels**

Add exact test identities only when an existing required registry governs that class of regression. Do not duplicate broad suite coverage merely to increase registry size.

- [ ] **Step 2: Run iOS package and app gates**

```bash
swift test --package-path Packages/MavioNetwork
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
Scripts/run-network-unit-tests.sh
```

- [ ] **Step 3: Run Android module and app gates**

```bash
cd ../mavio_android
./gradlew --no-daemon :mavio-network:test :mavio-network:check :mavio-app-networking:test :mavio-app-networking:check --rerun-tasks
```

- [ ] **Step 4: Run local contract validators and diff checks**

```bash
cd ../mavio_ios
ruby Scripts/validate-network-ci-config.rb
git diff --check
git -C Packages/MavioNetwork diff --check
git -C ../mavio_android diff --check
git -C ../mavio_android/mavio-network diff --check
```

Known out-of-scope coverage or checkout-pin failures must be recorded verbatim and must not trigger unrelated changes.

- [ ] **Step 5: Dispatch final multi-agent review**

Run independent reviewers for iOS concurrency/auth, Android coroutine/OkHttp lifecycle, parity/contracts, test quality, and production runtime risk. Resolve every new P1/P2 finding before completion.

- [ ] **Step 6: Mark issues complete and commit governance updates**

```bash
git add docs/superpowers/issues Scripts/run-network-unit-tests.sh Packages/MavioNetwork
git commit -m "test: gate runtime audit regressions"
git -C ../mavio_android add mavio-network
git -C ../mavio_android commit -m "build: advance network runtime fixes"
```
