# Network P2 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix all P2 network review findings with behavior-first tests.

**Architecture:** Keep the existing `Endpoint` / `NetworkDestination` / `NetworkClient` shape. Harden request lifecycle and diagnostics in place, add a default redirect delegate under `Session`, and close app refresh wiring through `MavioAPIClient.Dependencies`.

**Tech Stack:** Swift, XCTest, Swift Package Manager, Xcode unit tests, Foundation `URLSession`.

---

## Files

- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/PathSafety.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkLogging.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Mavio/Networking/AppTokenProvider.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `Mavio/Networking/AppNetworkLogger.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

### Task 1: Refresh cancellation and notification

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [ ] **Step 1: Write failing tests**

Add tests for:

```swift
func testRefreshTokenIfNeededThrowsCancellationWhenCancelledBeforeNearlyExpiredRefreshStarts() async throws
func testPreCancelledCoordinatorRefreshDoesNotStartProviderRefresh() async throws
func testRefreshFailureNotificationStillRunsAfterReportGateIsWon() async throws
```

- [ ] **Step 2: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'RefreshTokenIfNeededThrowsCancellationWhenCancelledBeforeNearlyExpiredRefreshStarts|PreCancelledCoordinatorRefreshDoesNotStartProviderRefresh|RefreshFailureNotificationStillRunsAfterReportGateIsWon'
```

Expected: new tests fail before implementation.

- [ ] **Step 3: Implement**

Change `refreshTokenIfNeeded` and `refreshTokenBestEffortIfNeeded` to check cancellation after awaited token state reads and before refresh. Add `try Task.checkCancellation()` before `TokenRefreshCoordinator.refreshFlight` joins or starts a flight. Move all cancellation checks in `notifyRefreshFailureIfNeeded` before `markReportedIfNeeded`; after the gate is won, always call `await provider.onRefreshFailed()`.

- [ ] **Step 4: Verify**

Run the same filtered Swift test command. Expected: all selected tests pass.

### Task 2: Progress relay lifecycle

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing tests**

Add tests for queued progress after success and failure:

```swift
func testQueuedUploadProgressDoesNotRunAfterSuccess()
func testQueuedUploadProgressReleasesHandlerAfterSuccess()
func testQueuedUploadProgressDoesNotRunAfterFailure()
```

- [ ] **Step 2: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'QueuedUploadProgressDoesNotRunAfterSuccess|QueuedUploadProgressReleasesHandlerAfterSuccess|QueuedUploadProgressDoesNotRunAfterFailure'
```

Expected: new tests fail before implementation.

- [ ] **Step 3: Implement**

Add `defer { progressRelay.cancel() }` in `NetworkClient.send` so success, failure, and cancellation release the progress closure.

- [ ] **Step 4: Verify**

Run the same filtered Swift test command. Expected: all selected tests pass.

### Task 3: Recursive path safety

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/PathSafety.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing tests**

Add coverage for double-encoded dot segments in Mavio paths, external destinations, and upload validators:

```swift
try MavioPath.dynamic("/users/%252e%252e/admin")
try ExternalDestination.https(URL(string: "https://uploads.example.com/upload/%252e%252e/secret")!)
try GeminiUploadEndpoints.directFileUpload(uploadURL: URL(string: "https://generativelanguage.googleapis.com/upload/%252e%252e/session")!, fileData: Data())
```

Each must throw `NetworkError.invalidURL`.

- [ ] **Step 2: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'DoubleEncoded|Polluted'
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testUploadURLValidatorsRejectDoubleEncodedDotSegments
```

Expected: new double-encoded tests fail before implementation.

- [ ] **Step 3: Implement**

Update `PathSafety.isTraversalSafe` to validate the original path and up to three decoded layers. Reject encoded slash/backslash, raw backslash, and `.` / `..` path segments at each layer.

- [ ] **Step 4: Verify**

Run the same commands. Expected: selected tests pass.

### Task 4: Default redirect policy

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing tests**

Add URLProtocol-backed tests:

```swift
func testDefaultManagedSessionRejectsCrossOriginRedirect() async throws
func testDefaultManagedSessionAllowsSameOriginRedirect() async throws
```

- [ ] **Step 2: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'DefaultManagedSession.*Redirect'
```

Expected: cross-origin redirect test fails before implementation.

- [ ] **Step 3: Implement**

Add a default `SafeRedirectDelegate` used when `makeCustomSession` receives no delegate. In `urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)`, allow only same scheme, host, and effective port; otherwise pass `nil`.

- [ ] **Step 4: Verify**

Run the same filtered Swift test command. Expected: selected tests pass.

### Task 5: App refresh wiring

**Files:**
- Modify: `Mavio/Networking/AppTokenProvider.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing test**

Add a test proving a custom `MavioAPIClient.Dependencies` refresh uses the dependency's custom network session/environment and not `MavioAPIClient.shared`.

- [ ] **Step 2: Run failing test**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testFactoryProducedClientRefreshUsesFactoryDependencies
```

Expected: new test fails before implementation.

- [ ] **Step 3: Implement**

Remove the global `MavioAPIClient.send` default from `AppTokenProvider`. In `MavioAPIClient.Dependencies`, build a refresh loader that sends `TokenRefreshEndpoint.endpoint` through a refresh-only `MavioNetwork.NetworkClient` using the same environment, device info, logger, and managed session.

- [ ] **Step 4: Verify**

Run the same Xcode command. Expected: selected test passes.

### Task 6: Failure diagnostics and URL query privacy

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkLogging.swift`
- Modify: `Mavio/Networking/AppNetworkLogger.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing tests**

Add tests proving failure events include safe diagnostics and URL query values are redacted:

```swift
func testHTTPFailureLogIncludesSafeDiagnosticSummary()
func testRequestLoggingRedactsNonSensitiveQueryValuesByDefault()
```

- [ ] **Step 2: Run failing tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'HTTPFailureLogIncludesSafeDiagnosticSummary|RequestLoggingRedactsNonSensitiveQueryValuesByDefault'
```

Expected: new tests fail before implementation.

- [ ] **Step 3: Implement**

Add `diagnosticSummary` to `NetworkLogEvent`. Populate it for `NetworkError` failures with `diagnosticSummary`. Change URL redaction so query values become `<redacted>` by default while preserving query names. Update `AppNetworkLogger` to emit safe scalar fields as public and URL/message/diagnostic text as private where appropriate.

- [ ] **Step 4: Verify**

Run the same filtered Swift test command. Expected: selected tests pass.

### Task 7: Full verification and review

**Files:**
- All modified files above.

- [ ] **Step 1: Run package tests**

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: 0 failures.

- [ ] **Step 2: Run App wiring tests**

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'
```

Expected: `TEST SUCCEEDED`.

- [ ] **Step 3: Subagent review**

Dispatch one spec-compliance reviewer and one code-quality reviewer over the final diff. Fix any blocking findings and rerun the affected tests.

## Self-Review

- Spec coverage: every P2 finding is mapped to exactly one implementation task.
- Placeholder scan: no TBD/TODO placeholders remain.
- Type consistency: all referenced files and symbols exist in the current codebase, except new tests/types intentionally introduced by the tasks.
- Workspace note: no git repository is present, so commit steps are omitted.
