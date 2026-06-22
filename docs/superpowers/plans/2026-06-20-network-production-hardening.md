# Network Production Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Harden the network framework against production credential leakage, trust-boundary bypasses, unsafe 401 replay, stale refresh commits, privacy leaks, and cancellation races.

**Architecture:** Make dangerous behavior opt-in instead of default. Keep trusted provider upload paths as typed factories, separate auth refresh from request replay, isolate session state, and preserve diagnostics through structured metadata rather than raw sensitive payloads.

**Tech Stack:** Swift 5.10, XCTest, Swift Package Manager, URLSession, Swift Concurrency actors, OSLog source probes.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift` for any new explicit credential/delegate policy only if needed.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift` for session isolation, redirect delegate composition, and upload cancellation.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift` to add replay policy.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift` to honor replay policy, classify proactive refresh failures, and avoid raw body exposure.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift` and `Support/PathSafety.swift` as needed for external host/IP policy.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift` for public raw-body privacy.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift` for cancellation-before-return.
- Modify `Mavio/Networking/AppAuthSessionCoordinator.swift` for stale commit errors.
- Modify `Mavio/Networking/AppDeviceInfoProvider.swift` and `Mavio/Networking/NetworkClient.swift` for app wiring and public delegate removal.
- Modify tests under `Packages/MavioNetwork/Tests/MavioNetworkTests` and `MavioTests/NetworkWiringTests.swift`.

## Task 1: Isolate URLSession Credentials and Seal Delegate Trust

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing credential-storage and app delegate-surface tests**

Add package test near existing session configuration tests:

```swift
func testCustomSessionDisablesSharedCredentialStorageForPresets() {
    let presets = [
        SessionConfiguration.default,
        .aiOptimized,
        .downloadOptimized,
        .uploadOptimized,
        .largeFileUploadOptimized
    ]

    for preset in presets {
        let sessionOwner = URLSessionNetworkSession.makeCustomSession(configuration: preset)
        defer { sessionOwner.invalidateAndCancel() }

        XCTAssertNil(sessionOwner.configuration.urlCredentialStorage)
    }
}
```

Add app source probe:

```swift
func testMavioAPIClientDoesNotExposePublicDelegateCustomSessionFactory() throws {
    let source = try appNetworkClientSource()

    XCTAssertFalse(
        source.contains("public static func createCustomSession(\n        configuration: SessionConfiguration = .default,\n        delegate: URLSessionDelegate?"),
        "Production app API must not expose arbitrary URLSessionDelegate injection"
    )
}
```

- [ ] **Step 2: Run tests to verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testCustomSessionDisablesSharedCredentialStorageForPresets
```

Expected: FAIL because `urlCredentialStorage` is currently non-nil.

Do not block Task 1 on an app test runner. Add the source probe in `MavioTests/NetworkWiringTests.swift`; it will be verified in the final app-test step and by source inspection if Xcode tests are unavailable in the shell.

- [ ] **Step 3: Implement minimal session isolation and public API removal**

In `NetworkSession.swift`, inside `makeCustomSession(configuration:delegate:configureURLSessionConfiguration:)`, set:

```swift
config.urlCredentialStorage = nil
```

In `Mavio/Networking/NetworkClient.swift`, remove the public overload:

```swift
public static func createCustomSession(
    configuration: SessionConfiguration = .default,
    delegate: URLSessionDelegate?
) -> ManagedURLSession
```

Keep the non-delegate `createCustomSession(configuration:)` overload.

- [ ] **Step 4: Harden explicit delegate redirects**

Change `SafeRedirectCompositeDelegate.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)` so the explicit delegate can only further restrict redirects. If it supplies a request, pass that request through `DefaultSafeRedirectDelegate`; if it supplies nil, complete nil.

- [ ] **Step 5: Run GREEN verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: PASS.

## Task 2: Enforce External Destination Trust Policies

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing external unsafe host tests**

Add to endpoint preparation tests:

```swift
func testExternalDestinationRejectsLocalAndPrivateNetworkTargets() throws {
    let rejected = [
        "https://localhost/upload",
        "https://127.0.0.1/upload",
        "https://10.0.0.1/upload",
        "https://172.16.0.1/upload",
        "https://192.168.1.1/upload",
        "https://169.254.1.1/upload",
        "https://[::1]/upload",
        "https://[fe80::1]/upload",
        "https://[fc00::1]/upload"
    ]

    for value in rejected {
        XCTAssertThrowsError(try ExternalDestination.https(URL(string: value)!))
    }
}
```

- [ ] **Step 2: Run test to verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests/testExternalDestinationRejectsLocalAndPrivateNetworkTargets
```

Expected: FAIL because generic HTTPS currently accepts these hosts.

- [ ] **Step 3: Implement host/IP policy**

In `ExternalDestination.https(_:)`, after parsing components, reject:

- `localhost`
- hosts ending in `.localhost`
- IPv4 loopback/private/link-local/reserved ranges
- IPv6 loopback, link-local `fe80::/10`, unique-local `fc00::/7`

Implement small local parsers in `NetworkDestination.swift` for IPv4 dotted-quad and bracketless IPv6 prefix checks. Do not add a new package dependency for this policy.

- [ ] **Step 4: Run GREEN verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests
```

Expected: PASS.

## Task 3: Split Auth Refresh from 401 Replay Safety

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [ ] **Step 1: Add failing default-no-replay test**

Add an endpoint helper that creates a POST body endpoint with default replay policy. Add test:

```swift
func testRefreshablePostBodyDoesNotRetryUnauthorizedByDefault() async throws {
    let provider = EndpointTokenProviderSpy(refreshResult: .success("new-token"))
    let session = EndpointAuthStubSession { request in
        endpointAuthResponse(status: .unauthorized, data: Data())
    }
    let client = makeEndpointAuthClient(provider: provider, session: session)

    do {
        _ = try await client.send(samplePostBodyEndpoint(auth: .refreshable))
        XCTFail("Expected unauthorized")
    } catch NetworkError.unauthorized {
    } catch {
        XCTFail("Expected unauthorized, got \(error)")
    }

    XCTAssertEqual(await session.requestCount(), 1)
    XCTAssertEqual(await provider.refreshCallCountValue(), 0)
}
```

- [ ] **Step 2: Run test to verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshablePostBodyDoesNotRetryUnauthorizedByDefault
```

Expected: FAIL because current pipeline refreshes and retries.

- [ ] **Step 3: Implement `EndpointReplayPolicy` and guard retry**

Add to `Endpoint.swift`:

```swift
public enum EndpointReplayPolicy: Sendable, Equatable {
    case automatic
    case replaySafe
    case never
}
```

Add `public let replayPolicy: EndpointReplayPolicy` to `Endpoint` with default `.automatic`.

In pipeline, only classify a refreshable 401 as retryable when `endpoint.allowsAutomaticReplayAfterRefresh` is true. Implement rule:

- `.replaySafe`: true
- `.never`: false
- `.automatic`: true only for `.plain` with GET-like safe methods, false for `.body`, `.uploadData`, `.uploadFile`, POST, PUT, PATCH

- [ ] **Step 4: Migrate existing replay-intended tests**

Any existing test that expects POST/upload replay must construct the endpoint with `replayPolicy: .replaySafe`.

- [ ] **Step 5: Add explicit replay-safe uploadData test**

Add test proving `.uploadData(..., replayPolicy: .replaySafe)` retries once, sends old token first, new token second, and preserves bytes.

- [ ] **Step 6: Run GREEN verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests
```

Expected: PASS.

## Task 4: Harden Refresh Commit and Proactive Failure Semantics

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write stale commit failing test**

Update `testAppAuthSessionCoordinatorCommitIgnoresStaleLoadedTokenMetadata` to expect a thrown stale commit error instead of silent success. The committed token must remain the newest staged token only after matching commit.

- [ ] **Step 2: Implement stale commit error**

In `AppAuthSessionCoordinator.commitRefreshedSession(_:)`, throw a small `AppAuthSessionCoordinatorError.staleRefreshCommit` when `refreshID` does not match `mostRecentLoadedSession`.

- [ ] **Step 3: Write terminal proactive refresh failure test**

Add test where token is nearly expired, refresh throws `NetworkError.unauthorized`, and the protected session closure fails if called. Assert `handleRefreshFailure()` is called once and send throws `.unauthorized`.

- [ ] **Step 4: Implement terminal classification**

In `refreshTokenBestEffortIfNeeded`, if the refresh-stage error should notify refresh failure, call `handleRefreshFailure` through existing failure gate and throw before request preparation. Keep transient request failures as fallback.

- [ ] **Step 5: Add public coordinator post-commit cancellation test**

Use existing `afterPreCommitCancellationCheck` test seam or a blocking commit auth session to cancel after commit begins and before public `refresh` returns. Assert `CancellationError`.

- [ ] **Step 6: Add return-before-success cancellation check**

In public `TokenRefreshCoordinator.refresh(using:scope:)`, store the context, run `try Task.checkCancellation()`, then return `context.result`.

- [ ] **Step 7: Run GREEN verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests
```

Expected: PASS.

## Task 5: Reduce Privacy and Progress-Cancellation Risk

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Mavio/Networking/AppDeviceInfoProvider.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write raw-body privacy source probe**

Add a source-probe test asserting `RetainedResponseBody.data` is not declared as `public let data`. Update existing package tests to inspect bytes through `@testable import` internal access or through metadata fields where byte equality is not the behavior under test.

- [ ] **Step 2: Implement raw body privacy**

Change `RetainedResponseBody.data` visibility from `public` to package/internal and expose safe public metadata:

```swift
public let originalByteCount: Int
public let isTruncated: Bool
public var count: Int { data.count }
public var isEmpty: Bool { data.isEmpty }
```

Keep package tests using `@testable import` able to inspect bytes where necessary.

- [ ] **Step 3: Write upload-final-progress cancellation test**

Use an existing upload URLProtocol/gate to cancel after upload returns and before `reporter.finish()`. Assert progress values do not contain final `1.0`.

- [ ] **Step 4: Implement finish cancellation check**

In `URLSessionNetworkSession.upload`, after `uploadWithProgress` returns and before `reporter.finish()`, run:

```swift
try Task.checkCancellation()
```

- [ ] **Step 5: Replace runtime UIKit reads**

Change `AppDeviceInfoProvider` stored values to immutable lets initialized in `init`, for example:

```swift
public struct AppDeviceInfoProvider: MavioNetwork.DeviceInfoProviding {
    public let appId: String
    public let appVersion: String
    public let osName: String
    public let osVersion: String
    public let deviceModel: String
}
```

Default initializer may still read `UIDevice.current` during construction; request preparation must only read stored values.

- [ ] **Step 6: Run GREEN verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
swift test --package-path Packages/MavioNetwork --filter NetworkErrorBackendTests
```

Expected: PASS.

## Task 6: Add Regression Guards for App Wiring and Logger Privacy

**Files:**
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Add app logger privacy source probe**

Add test reading `Mavio/Networking/AppNetworkLogger.swift` and asserting all `diagnostic=` and `message=` interpolations use `privacy: .private`.

- [ ] **Step 2: Add facade shared-client source probe**

Add test reading `Mavio/Networking/NetworkClient.swift` and asserting `MavioAPIClient.send` body contains `try await shared.send(endpoint, progress: progressHandler)` and does not instantiate `NetworkClient(` inside the send method.

- [ ] **Step 3: Run app test verification**

Run package tests from the shell. For `MavioTests`, run source-probe verification by reading the target source files in tests; if Xcode project metadata is absent from this workspace, report app test execution as unavailable rather than inventing a command.

## Final Verification

- [ ] Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all package tests pass.

- [ ] Do not run an invented app/Xcode command from this workspace because no `.xcodeproj` or `.xcworkspace` is present. Verify app wiring guards by source probes and report that app target execution was unavailable in this checkout.

- [ ] Run source search:

```bash
rg -n "urlCredentialStorage|createCustomSession\\([^\\n]*delegate|URLSessionDelegate\\?|replayPolicy|RetainedResponseBody|UIDevice.current|privacy: \\.public" Packages/MavioNetwork/Sources Mavio/Networking Packages/MavioNetwork/Tests MavioTests
```

Expected: remaining matches are intentional and covered by tests.
