# Network Rereview Follow-Up Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the July 5 rereview follow-up findings with minimal runtime, test, and documentation changes while keeping URL/host/path/baseURL hardening deferred.

**Architecture:** Reuse existing deep mechanisms: iOS `URLSession.AsyncBytes.task.cancel()` for raw response termination, existing upload replay snapshot guards for Gemini file upload stability, existing logical retry budget helpers for retry delay gating, and existing CI/doc validators. Public API changes are avoided except for already-approved endpoint replay policy choices.

**Tech Stack:** Swift/XCTest/SwiftPM/Xcode; Kotlin/JVM/coroutines/OkHttp/Gradle/Jacoco; local markdown issue tracker.

---

### Task 1: Correct TLS And Review Documentation State

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/2026-06-30-multi-agent-strict-review.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-round-2-phase-6-final-verification-review.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/plans/2026-07-04-network-rereview-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

- [ ] **Step 1: Update current review state**

Add a `2026-07-05 Current Review State` section to the README stating:

```markdown
## 2026-07-05 Current Review State

The latest cross-repo pins are recorded in `docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md`.
Production certificate/SPKI pinning is not enabled. TLS 1.2/1.3 version constraints and DEBUG-only proxy trust are active runtime controls, but they are not production pinning. Production pinning remains blocked by `docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md`.
```

- [ ] **Step 2: Correct the stale TLS claim**

In `2026-06-30-multi-agent-strict-review.md`, replace the claim that TLS pinning is a symmetric active runtime control with explicit wording:

```markdown
TLS note, reconciled 2026-07-05: this review used "TLS pinning" too broadly. Current production code enforces TLS version constraints and keeps DEBUG proxy trust out of release builds, but production certificate/SPKI pinning is not enabled and remains a HITL security decision.
```

- [ ] **Step 3: Clean tracker contradictions**

For `2026-07-05-round-2-phase-6-final-verification-review.md`, keep `Status: complete` only if the acceptance criteria are checked as superseded by later July 5 verification, and add a completion note:

```markdown
- Acceptance criteria are checked to indicate supersession by later July 5 final verification, not that this stale round-2 review is fresh work.
```

In historical plans, either check completed final verification boxes or add a short historical/superseded note. Replace any iOS-local `Scripts/validate-network-contract-fixture-mirror.sh` command with:

```bash
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh
```

- [ ] **Step 4: Verify docs**

Run:

```bash
rg -n "TLS pinning|SPKI|f95ba5ce|a0648c038|66278c229|validate-network-contract-fixture-mirror.sh" docs/network-review docs/superpowers
```

Expected: any remaining `TLS pinning` hits describe the current disabled/HITL state; old pins are absent from current-state notes; fixture mirror commands use the Android script path.

### Task 2: Cancel iOS Raw URLSession Bytes On Local Body Limit Termination

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing tests**

Add tests that exercise a borrowed/raw `ManagedURLSession(urlSession:)` without a delegate router:

```swift
func testRawSessionDataResponseCancelsTaskWhenContentLengthExceedsTerminalLimit() async throws
func testRawSessionDataResponseCancelsTaskWhenStreamingExceedsCollectionLimit() async throws
```

Use the existing URLProtocol test pattern in `NetworkPipelineTests.swift`. The protocol should expose a cancellation observation, then the test should assert cancellation after the request fails with the expected response-size error.

- [ ] **Step 2: Run red**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter 'NetworkPipelineTests/testRawSessionDataResponseCancelsTaskWhenContentLengthExceedsTerminalLimit|NetworkPipelineTests/testRawSessionDataResponseCancelsTaskWhenStreamingExceedsCollectionLimit'
```

Expected: FAIL because the raw async-bytes task is not cancelled at the early throw sites.

- [ ] **Step 3: Implement green**

In `collectRawSessionDataResponse`, call `bytes.task.cancel()` immediately before each local early termination:

```swift
bytes.task.cancel()
throw ResponseBodyLimitExceededHTTPError(...)
```

and:

```swift
bytes.task.cancel()
throw NetworkError.responseTooLarge(...)
```

Do not change the delegate-router collector path.

- [ ] **Step 4: Verify green**

Run the focused SwiftPM tests from Step 2. Expected: PASS.

### Task 3: Make Gemini Direct File Upload Use Existing Replay Snapshot Guard

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GeminiUploadRequests.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`

- [ ] **Step 1: Write failing endpoint tests**

Add iOS and Android tests asserting file-path Gemini direct uploads are replay-safe while data uploads remain automatic:

```swift
XCTAssertEqual(endpoint.replayPolicy, .replaySafe)
```

```kotlin
assertEquals(EndpointReplayPolicy.ReplaySafe, endpoint.replayPolicy)
```

Also assert the `fileData`/`UploadData` overload keeps `.automatic` / `Automatic`.

- [ ] **Step 2: Run red**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home /Users/leoqin/Developer/Mavio/mavio_android/gradlew -p /Users/leoqin/Developer/Mavio/mavio_android :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest'
```

Expected: the new file-upload replay-policy assertions fail.

- [ ] **Step 3: Implement green**

In both `makeDirectFileUpload` helpers, add a replay policy parameter defaulted to automatic and pass `.replaySafe` / `EndpointReplayPolicy.ReplaySafe` only from the file-path overload:

```swift
replayPolicy: EndpointReplayPolicy = .automatic
```

```kotlin
replayPolicy: EndpointReplayPolicy = EndpointReplayPolicy.Automatic
```

Then pass it into the `Endpoint` initializer.

- [ ] **Step 4: Verify green**

Run the iOS and Android focused tests from Step 2. Expected: PASS.

### Task 4: Fail Fast When Android Retry Delay Consumes Remaining Budget

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write the failing test**

Add a test near the existing HTTP retry budget tests:

```kotlin
fun `HTTP status retry does not sleep when delay consumes remaining logical budget`() = runTest
```

The transport should return 503 with `Retry-After` equal to the remaining logical budget. The retry sleeper should fail the test if invoked.

- [ ] **Step 2: Run red**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home /Users/leoqin/Developer/Mavio/mavio_android/gradlew -p /Users/leoqin/Developer/Mavio/mavio_android :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.HTTP status retry does not sleep when delay consumes remaining logical budget'
```

Expected: FAIL because current code sleeps before discovering no retry can start.

- [ ] **Step 3: Implement green**

Before `sleepBeforeTransportRetry(decision.delay)`, add a private helper:

```kotlin
private fun canSleepAndStartRetry(logicalDeadlineNanos: Long?, delay: Duration): Boolean
```

It should return false when `delay >= remainingLogicalBudget(logicalDeadlineNanos)`. Use it in transport retry and HTTP status retry branches before sleeping. Do not add public API.

- [ ] **Step 4: Verify green**

Run focused `NetworkPipelineTest` for retry tests. Expected: PASS.

### Task 5: Targeted Test And CI Guardrail Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppNetworkLogger.swift` if a formatter seam is needed
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify docs only for `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml` policy unless a trigger is explicitly approved.

- [ ] **Step 1: Strengthen Android coverage list**

Add these classes to `criticalNetworkCoverageClassIncludes`:

```kotlin
"com/mavio/network/core/EndpointPipeline*.class",
"com/mavio/network/auth/TokenRefreshCoordinator*.class",
"com/mavio/network/session/OkHttpNetworkTransport*.class",
"com/mavio/network/session/ResponseBodyCollector*.class",
"com/mavio/network/session/UploadProgressRequestBody*.class"
```

- [ ] **Step 2: Stabilize or guard the Android response-body cancellation test**

Either replace real-time dispatcher waiting in `canceling during response body collection stops collection` with `CompletableDeferred` synchronization, or add the test to the existing flake/source audit guard if the current synchronization is already deterministic enough after inspection.

- [ ] **Step 3: Add iOS logger behavior assertion**

Prefer a small formatter seam over source-string-only checks. Add a test that constructs a `NetworkObservationEvent` containing sensitive diagnostic/message text and asserts the emitted formatted text does not include raw diagnostic/message fields.

- [ ] **Step 4: Document real-backend gate policy**

Do not add automatic real-backend triggers unless approved. Record in docs that `network-real-backend.yml` is a manual/release gate and must be run before release candidate promotion.

- [ ] **Step 5: Verify**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home /Users/leoqin/Developer/Mavio/mavio_android/gradlew -p /Users/leoqin/Developer/Mavio/mavio_android :mavio-network:check :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest'
```

Expected: PASS.

### Task 6: Final Verification And Review

**Files:**
- Update phase issue files created for this plan under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`
- No production code changes unless previous task review requires fixes.

- [ ] **Step 1: Run validators**

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh
```

- [ ] **Step 2: Run changed-area tests**

Run the focused iOS and Android tests from Tasks 2-5.

- [ ] **Step 3: Run diff checks**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
```

- [ ] **Step 4: Dispatch multi-agent review**

Use read-only reviewers for runtime, parity, CI, tests, docs, and security. Fix Critical/High/Important findings before completion.
