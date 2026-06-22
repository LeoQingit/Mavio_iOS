# Network Managed Session API Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the public raw URLSession ownership footgun and tighten the remaining public API/documentation contracts around managed sessions, debug metadata, and Mavio paths.

**Architecture:** Keep production URLSession ownership behind `ManagedURLSession`. Preserve internal raw URLSession construction for package integration tests and custom `NetworkSession` injection, but remove it from the public API surface. Add explicit app-level delegate passthrough and focused behavior tests for the public contracts.

**Tech Stack:** Swift, XCTest, Swift Package Manager, Xcode iOS simulator tests.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
  - Make `URLSessionNetworkSession(urlSession:)` internal and document the managed-session public path.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
  - Document `MavioPath.dynamic(_:)` as accepting unencoded paths.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkEnvironment.swift`
  - Document `isDebug` as metadata only.
- Modify `Mavio/Networking/NetworkClient.swift`
  - Add app-level `createCustomSession(configuration:delegate:delegateQueue:)`.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Tighten public API surface test for raw URLSession initializer.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
  - Add Mavio literal percent path behavior test.
- Modify `MavioTests/NetworkWiringTests.swift`
  - Add app-level delegate passthrough test.

## Task 1: Remove Public Raw URLSession Initializer

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`

- [ ] **Step 1: Write failing API surface test**

Update `testURLSessionNetworkSessionInitializerSurfaceHasNoSharedDefaultOrIgnoredDebugFlag` to also reject any public raw URLSession initializer:

```swift
XCTAssertFalse(
    source.matches(#"public\s+init\s*\(\s*urlSession:\s*URLSession"#),
    "URLSessionNetworkSession raw URLSession initializer must not be public; production callers should use ManagedURLSession"
)
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter testURLSessionNetworkSessionInitializerSurfaceHasNoSharedDefaultOrIgnoredDebugFlag
```

Expected: FAIL because `public init(urlSession:)` currently exists.

- [ ] **Step 3: Make minimal implementation**

Change `URLSessionNetworkSession` in `NetworkSession.swift` from:

```swift
public init(urlSession: URLSession) {
    self.urlSession = urlSession
    self.sessionOwner = nil
}
```

to:

```swift
init(urlSession: URLSession) {
    self.urlSession = urlSession
    self.sessionOwner = nil
}
```

Add a short doc comment to `public init(managedSession:)`:

```swift
/// Creates a URLSession-backed network session whose lifecycle is owned by
/// `ManagedURLSession`. Public production callers should use this initializer
/// or `makeCustomSession(...)` instead of passing raw URLSession instances.
```

- [ ] **Step 4: Run targeted tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'testURLSessionNetworkSessionInitializerSurfaceHasNoSharedDefaultOrIgnoredDebugFlag|URLSession'
```

Expected: PASS.

## Task 2: Add App-Level Delegate Passthrough

**Files:**
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`

- [ ] **Step 1: Write failing app wiring test**

Add an XCTest that verifies `MavioAPIClient.createCustomSession` accepts and wires a delegate:

```swift
func testAppAPIClientCreateCustomSessionPassesDelegateInputs() {
    let invalidationExpectation = expectation(description: "delegate receives invalidation")
    let delegate = AppSessionInvalidationProbe(expectation: invalidationExpectation)
    let delegateQueue = OperationQueue()
    delegateQueue.name = "com.mavio.tests.custom-delegate"
    delegateQueue.maxConcurrentOperationCount = 1

    let sessionOwner = MavioAPIClient.createCustomSession(
        configuration: .default,
        delegate: delegate,
        delegateQueue: delegateQueue
    )

    sessionOwner.invalidateAndCancel()

    wait(for: [invalidationExpectation], timeout: 2.0)
    XCTAssertEqual(delegateQueue.name, "com.mavio.tests.custom-delegate")
}

private final class AppSessionInvalidationProbe: NSObject, URLSessionDelegate {
    private let expectation: XCTestExpectation

    init(expectation: XCTestExpectation) {
        self.expectation = expectation
    }

    func urlSession(_ session: URLSession, didBecomeInvalidWithError error: Error?) {
        expectation.fulfill()
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppAPIClientCreateCustomSessionPassesDelegateInputs
```

Expected: build FAIL because the app API does not yet expose delegate parameters.

- [ ] **Step 3: Implement delegate passthrough**

Add this overload to `MavioAPIClient`:

```swift
public static func createCustomSession(
    configuration: SessionConfiguration = .default,
    delegate: URLSessionDelegate?,
    delegateQueue: OperationQueue? = nil
) -> ManagedURLSession {
    MavioNetwork.URLSessionNetworkSession.makeCustomSession(
        configuration: configuration,
        delegate: delegate,
        delegateQueue: delegateQueue
    )
}
```

- [ ] **Step 4: Run targeted app test**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppAPIClientCreateCustomSessionPassesDelegateInputs
```

Expected: PASS.

## Task 3: Document Debug and Mavio Path Contracts

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkEnvironment.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [ ] **Step 1: Write failing Mavio path behavior test**

Add this test to `EndpointPreparationTests`:

```swift
func testMavioPathTreatsLiteralPercentAsUnencodedPathText() async throws {
    let client = makeClient(token: nil)
    let endpoint = Endpoint<Data>(
        destination: .mavio(path: try MavioPath.dynamic("/files/100%complete"), auth: .none),
        method: .get,
        responseDecoder: .rawData
    )

    let request = try await client.prepare(endpoint).urlRequest

    XCTAssertEqual(request.url?.absoluteString, "https://api.mavio.test/files/100%25complete")
}
```

- [ ] **Step 2: Run test to verify current behavior**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter testMavioPathTreatsLiteralPercentAsUnencodedPathText
```

Expected: PASS if current behavior already matches the desired contract. If it passes immediately, treat this as characterization coverage and continue with documentation-only implementation.

- [ ] **Step 3: Add contract comments**

In `NetworkDestination.swift`, add a doc comment to `MavioPath.dynamic(_:)`:

```swift
/// Builds a Mavio API path from unencoded path text. Pass `/users/me`, not an
/// already-percent-encoded path; literal percent characters are encoded when
/// the request URL is prepared.
```

In `NetworkEnvironment.swift`, expand the `isDebug` property comment:

```swift
/// Environment metadata for app-level routing or diagnostics. This flag does
/// not enable proxy trust, TLS bypass, cookies, redirects, or session changes.
```

- [ ] **Step 4: Run targeted package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'testMavioPathTreatsLiteralPercentAsUnencodedPathText|EndpointPreparationTests|NetworkPipelineTests'
```

Expected: PASS.

## Task 4: Final Verification

**Files:**
- No code changes beyond Tasks 1-3.

- [ ] **Step 1: Run package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: PASS.

- [ ] **Step 2: Run app tests**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'
```

Expected: PASS.

- [ ] **Step 3: Check repository state**

Run:

```bash
git status --short
```

Expected in this workspace: command may report `not a git repository`; if so, report that no commit was created.

## Plan Self-Review

- Covers every requirement from `docs/superpowers/specs/2026-06-20-network-managed-session-api-design.md`.
- No placeholders remain.
- Task 1 intentionally makes a public API breaking change to match the selected stricter managed-session direction.
- Task 3 includes characterization coverage even if the behavior already exists, because the missing piece is the public contract.
