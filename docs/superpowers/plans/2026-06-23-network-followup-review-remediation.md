# Network Follow-up Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix every accepted follow-up network review finding while preserving the current hardened production behavior.

**Architecture:** Keep `NetworkSession`'s new source-breaking contract, make credential-bearing external requests non-cacheable, remove raw upload fallback semantics that cannot enforce transport-time limits, tighten token refresh and terminal `401` state machines, then mechanically split `NetworkSession.swift` into focused private implementation files.

**Tech Stack:** Swift Package Manager, XCTest, Foundation `URLSession`, nested package `Packages/MavioNetwork`, parent Xcode project `Mavio.xcodeproj`.

---

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`: sensitive-header non-cacheable detection.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`: contextual `401` response body limit exemption and terminal unauthorized limit enforcement.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`: commit-point cancellation invariant in `register`.
- Modify then split `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`: remove raw upload fallback, keep public protocol and `URLSessionNetworkSession` entry points.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionDelegateRouter.swift`: move delegate router.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`: move collector and `Int.safelyAdding`.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift`: move safe redirect/cache delegates.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`: move upload progress reporter, upload task state if still used, and `UploadBody.expectedBytes`.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`: external compile probe for the new `NetworkSession` conformer requirement.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift` and/or `NetworkPipelineTests.swift`: sensitive-header cache marker tests.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`: raw upload removal, no dead helper reference, managed upload limit regression.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`: commit-point cancellation race test.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`: terminal `401` body-limit tests.
- Modify `MavioTests/NetworkWiringTests.swift` only if protocol/test helper fallout requires it.

## Task 1: Lock NetworkSession API Contract And External Auth Cache Policy

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Optional modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add a compile probe for a new-signature external NetworkSession conformer**

In `EndpointModelTests.testEndpointPublicStoredPropertiesAreImmutableForPackageConsumers`, extend the probe package source so it declares a public or internal conformer like:

```swift
import Foundation
import MavioNetwork

actor ExternalSessionConformer: NetworkSession {
    func data(
        for request: URLRequest,
        responseBodyLimit: ResponseBodyLimit
    ) async throws -> (Data, HTTPURLResponse) {
        (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    func upload(
        for request: URLRequest,
        body: UploadBody,
        responseBodyLimit: ResponseBodyLimit,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, HTTPURLResponse) {
        progress?(1)
        return (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
```

Keep the old signatures out of the conformer. The probe should fail if `NetworkSession` requirements change again.

- [ ] **Step 2: Run the compile probe test**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testEndpointPublicStoredPropertiesAreImmutableForPackageConsumers
```

Expected before production changes: PASS. This is a contract-locking test, not a red test.

- [ ] **Step 3: Add failing sensitive-header non-cacheable tests**

Add tests near existing non-cacheable marker tests. Cover at least:

```swift
func testExternalAuthorizationHeaderMarksRequestNonCacheable() async throws
func testExternalAPIKeyHeaderMarksRequestNonCacheable() async throws
func testExternalPublicRequestWithoutSensitiveHeadersDoesNotMarkNonCacheable() async throws
```

The test should prepare an external endpoint with headers such as:

```swift
headers: ["Authorization": "Bearer third-party-token"]
headers: ["X-Api-Key": "secret"]
```

Assert:

```swift
let marker = URLProtocol.property(
    forKey: URLSessionNetworkSession.nonCacheableRequestPropertyKey,
    in: prepared.urlRequest
) as? Bool
XCTAssertEqual(marker, true)
```

For the public request, assert the marker is nil/false.

- [ ] **Step 4: Run the sensitive-header tests and verify they fail**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointPreparationTests/testExternal(AuthorizationHeaderMarksRequestNonCacheable|APIKeyHeaderMarksRequestNonCacheable|PublicRequestWithoutSensitiveHeadersDoesNotMarkNonCacheable)'
```

Expected: the first two tests fail because `markNonCacheableIfNeeded` only handles `.noStore` and authenticated Mavio today.

- [ ] **Step 5: Implement sensitive-header non-cacheable detection**

In `PreparedRequest.swift`, add a narrowly scoped helper:

```swift
private var sensitiveCacheBypassHeaderNames: Set<String> {
    [
        "authorization",
        "proxy-authorization",
        "cookie",
        "x-api-key",
        "api-key"
    ]
}

private func containsSensitiveCacheBypassHeader(_ request: URLRequest) -> Bool {
    guard let headers = request.allHTTPHeaderFields else {
        return false
    }

    return headers.keys.contains { sensitiveCacheBypassHeaderNames.contains($0.lowercased()) }
}
```

Then change `markNonCacheableIfNeeded` to:

```swift
guard endpoint.cachePolicy == .noStore
    || endpoint.destination.isAuthenticatedMavio
    || containsSensitiveCacheBypassHeader(request) else {
    return request
}
```

- [ ] **Step 6: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests/testEndpointPublicStoredPropertiesAreImmutableForPackageConsumers|EndpointPreparationTests/testExternal(AuthorizationHeaderMarksRequestNonCacheable|APIKeyHeaderMarksRequestNonCacheable|PublicRequestWithoutSensitiveHeadersDoesNotMarkNonCacheable)'
```

Expected: PASS.

- [ ] **Step 7: Commit Task 1 in nested package**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/PreparedRequest.swift Tests/MavioNetworkTests/EndpointModelTests.swift Tests/MavioNetworkTests/EndpointPreparationTests.swift
git -C Packages/MavioNetwork commit -m "fix: prevent caching credentialed external requests"
```

## Task 2: Remove Raw Upload Fallback And Dead Upload Helper

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add source-level tests that reject raw upload fallback and dead helper**

Add or update tests in `NetworkPipelineTests`:

```swift
func testURLSessionUploadImplementationDoesNotUseCompletionHandlerFallback() throws {
    let source = try networkSessionSource()
    XCTAssertFalse(source.contains("uploadRawSession("))
    XCTAssertFalse(source.contains("uploadRawSessionTask("))
    XCTAssertFalse(source.contains("resumeUploadContinuation("))
    XCTAssertFalse(source.contains("uploadWithProgress("))
}
```

Update `testURLSessionUploadImplementationUsesUploadTasksForDataAndFileBodies` so it still verifies `makeUploadTask` uses upload tasks, but does not require completion-handler overloads. Use source assertions for:

```swift
source.contains("urlSession.uploadTask(with: request, fromFile: fileURL)")
source.contains("urlSession.uploadTask(with: request, from: bodyData)")
```

and add assertions that completion-handler overload snippets are absent:

```swift
XCTAssertFalse(source.contains("uploadTask(with: request, fromFile: fileURL) {"))
XCTAssertFalse(source.contains("uploadTask(with: request, from: bodyData) {"))
```

- [ ] **Step 2: Run the new source-level tests and verify failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSessionUploadImplementation(DoesNotUseCompletionHandlerFallback|UsesUploadTasksForDataAndFileBodies)'
```

Expected: the new fallback rejection fails because `uploadRawSession`, `uploadRawSessionTask`, and completion handlers still exist.

- [ ] **Step 3: Remove raw upload fallback production code**

In `URLSessionNetworkSession.upload`, replace the raw-session `else` branch with a clear unsupported internal path:

```swift
guard let delegateRouter else {
    throw NetworkError.invalidRequest(
        reason: "URLSessionNetworkSession upload requires a managed session so responseBodyLimit can be enforced during transport."
    )
}

(data, response) = try await collectUploadResponse(
    for: request,
    body: body,
    responseBodyLimit: responseBodyLimit,
    reporter: reporter,
    delegateRouter: delegateRouter
)
```

Delete these private helpers from `NetworkSession.swift`:

```swift
uploadWithProgress
uploadRawSession
uploadRawSessionTask
resumeUploadContinuation
UploadTaskState
```

Keep `makeUploadTask(for:body:)`; it creates delegate-backed upload tasks and is still required by `collectUploadResponse`.

- [ ] **Step 4: Update tests that intentionally use raw URLSession upload**

Find raw upload tests:

```bash
rg -n "URLSessionNetworkSession\\(urlSession: session\\)|upload\\(" Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift
```

For tests that are meant to validate upload progress/cancellation behavior, switch to a managed session, for example:

```swift
let sessionOwner = URLSessionNetworkSession.makeCustomSession { configuration in
    configuration.protocolClasses = [UploadEchoURLProtocol.self]
}
defer { sessionOwner.invalidateAndCancel() }
let networkSession = URLSessionNetworkSession(managedSession: sessionOwner)
```

If a test specifically validates raw upload fallback, delete or rewrite it to assert managed-session-only upload semantics.

- [ ] **Step 5: Run focused upload tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSession(UploadResponseStopsWhenResponseBodyLimitIsExceeded|UploadImplementationDoesNotUseCompletionHandlerFallback|UploadImplementationUsesUploadTasksForDataAndFileBodies|UploadWithProgress|UploadFile|UploadData|ManagedSessionUpload)'
```

Expected: PASS. The exact filter can over-select; all selected upload tests must pass.

- [ ] **Step 6: Commit Task 2 in nested package**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: require managed sessions for uploads"
```

## Task 3: Preserve Refresh Commit After Cancelled Registration

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [ ] **Step 1: Add a regression test for cancelled registration after commit begins**

Add a test named:

```swift
func testCancelledRegistrationAfterCommitBeginsDoesNotCancelCommit() async throws
```

Use the existing `TokenRefreshCoordinator(afterPreCommitCancellationCheck:)` hook. The shape should be:

```swift
let commitGate = AsyncGate()
let provider = ControlledCoordinatorTokenProvider(refreshStarted: refreshStarted)
let coordinator = TokenRefreshCoordinator {
    await commitGate.wait()
}
let scope = TokenRefreshScope()

let firstWaiter = Task {
    try await coordinator.refresh(using: provider, scope: scope)
}
await fulfillment(of: [refreshStarted], timeout: 1.0)
await waitUntilActiveWaiterCount(1, coordinator: coordinator, scope: scope)
await provider.releaseRefresh()

let cancelledWaiterReady = expectation(description: "cancelled waiter registered")
let cancelledWaiter = Task {
    cancelledWaiterReady.fulfill()
    return try await coordinator.refresh(using: provider, scope: scope)
}
await fulfillment(of: [cancelledWaiterReady], timeout: 1.0)
cancelledWaiter.cancel()
await commitGate.open()

let firstResult = try await firstWaiter.value
XCTAssertEqual(firstResult.accessToken, "new-token")
_ = try? await cancelledWaiter.value
XCTAssertEqual(await provider.commitCallCountValue(), 1)
XCTAssertEqual(await provider.refreshCallCountValue(), 1)
```

If this setup does not hit the narrow `register` path deterministically, add a package-internal test hook to `TokenRefreshFlight` only under existing test visibility patterns. Keep the hook out of public API.

- [ ] **Step 2: Run the regression test and verify failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests/testCancelledRegistrationAfterCommitBeginsDoesNotCancelCommit
```

Expected: FAIL before the fix if the race is reproduced; if the existing hook cannot deterministically hit it, first add the minimal internal hook and confirm failure.

- [ ] **Step 3: Fix `TokenRefreshFlight.register`**

Change the cancellation branch to preserve commit-point semantics:

```swift
} else if Task.isCancelled || didRequestTaskCancellation {
    if result == nil, didBeginCommit {
        waiters[waiterID] = continuation
    } else {
        activeWaiters.remove(waiterID)
        shouldResumeCancellation = true
        if result == nil, activeWaiters.isEmpty, !didRequestTaskCancellation {
            didRequestTaskCancellation = true
            taskToCancel = task
        }
    }
}
```

Do not call `startTaskIfNeeded()` for the commit-attached waiter; the shared task already exists.

- [ ] **Step 4: Run coordinator tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Expected: PASS.

- [ ] **Step 5: Commit Task 3 in nested package**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift
git -C Packages/MavioNetwork commit -m "fix: preserve refresh commit after waiter cancellation"
```

## Task 4: Enforce Body Limits For Terminal Refreshable 401

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [ ] **Step 1: Add terminal 401 body-limit tests**

Add tests near `testRefreshableEndpoint401BodyLimitDoesNotBlockRefreshRetry`:

```swift
func testRefreshableEndpointRetryUnauthorizedBodyLimitThrowsResponseTooLarge() async throws
func testRefreshableEndpointUnauthorizedWithoutAuthSessionBodyLimitThrowsResponseTooLarge() async throws
```

For retry unauthorized:

```swift
let provider = EndpointTokenProviderSpy(refreshResult: .success("new-token"))
let oversizedRetryBody = #"{"code":"Unauthorized","detail":{"reason":"retry"},"msg":"still expired"}"#.data(using: .utf8)!
XCTAssertGreaterThan(oversizedRetryBody.count, 20)
let session = EndpointAuthStubSession { request in
    switch request.value(forHTTPHeaderField: "Authorization") {
    case "Bearer old-token":
        return endpointAuthResponse(status: .unauthorized, data: originalBody)
    case "Bearer new-token":
        return endpointAuthResponse(status: .unauthorized, data: oversizedRetryBody)
    default:
        return endpointAuthResponse(status: .internalServerError, data: Data())
    }
}
let endpoint = Endpoint<EndpointAuthSampleResponse>(
    destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
    method: .get,
    responseBodyLimit: .bytes(20),
    responseDecoder: .json()
)
```

Assert `NetworkError.responseTooLarge(_, 20)`.

For no auth session:

```swift
let session = EndpointAuthStubSession { _ in
    endpointAuthResponse(status: .unauthorized, data: oversizedBody)
}
let client = makeEndpointAuthClient(provider: nil, session: session)
```

Use a refreshable Mavio GET endpoint with `.bytes(20)`, and assert `responseTooLarge`.

- [ ] **Step 2: Run terminal 401 tests and verify failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/testRefreshableEndpoint(RetryUnauthorizedBodyLimitThrowsResponseTooLarge|UnauthorizedWithoutAuthSessionBodyLimitThrowsResponseTooLarge|401BodyLimitDoesNotBlockRefreshRetry)'
```

Expected: new terminal tests fail before the fix; the existing first-401 replay test still passes.

- [ ] **Step 3: Make 401 exemption contextual**

Change the call at request preparation from:

```swift
responseBodyLimitExemptStatusCodes(for: endpoint)
```

to:

```swift
responseBodyLimitExemptStatusCodes(
    for: endpoint,
    hasRetriedAfterRefresh: hasRetriedAfterRefresh
)
```

Change the helper to:

```swift
func responseBodyLimitExemptStatusCodes<Response: Sendable>(
    for endpoint: Endpoint<Response>,
    hasRetriedAfterRefresh: Bool
) -> Set<Int> {
    guard !hasRetriedAfterRefresh,
          authSession != nil,
          case .mavio(_, .refreshable) = endpoint.destination,
          allowsReplayAfterRefresh(endpoint) else {
        return []
    }

    return [HTTPStatusCode.unauthorized.rawValue]
}
```

- [ ] **Step 4: Enforce endpoint body limit before surfacing terminal unauthorized from refresh handling**

In `handleRefreshableUnauthorizedFailure` or `refreshAndRetryIfPossible`, before throwing a terminal original unauthorized error because retry is unavailable or already used, call:

```swift
try enforceResponseBodyLimit(endpoint.responseBodyLimit, byteCount: unauthorizedBody.data.count)
```

Use the retained/truncated unauthorized body count available in `UnauthorizedFailureBody`. If the type does not expose `data`, add an internal computed property for byte count.

- [ ] **Step 5: Run endpoint auth policy tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests
```

Expected: PASS.

- [ ] **Step 6: Commit Task 4 in nested package**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
git -C Packages/MavioNetwork commit -m "fix: enforce body limits for terminal unauthorized responses"
```

## Task 5: Split NetworkSession Private Implementation

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionDelegateRouter.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`
- Modify tests only if source-string tests need path helpers updated.

- [ ] **Step 1: Move `URLSessionDelegateRouter`**

Move the complete `final class URLSessionDelegateRouter` from `NetworkSession.swift` into `URLSessionDelegateRouter.swift`.

Keep it internal and unchanged:

```swift
import Foundation

final class URLSessionDelegateRouter: NSObject, URLSessionDelegate, URLSessionTaskDelegate, URLSessionDataDelegate {
    // Move the full existing class body from NetworkSession.swift without changing method bodies.
}
```

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testManagedSessionCollectorPathForwardsCacheDelegate
```

Expected: PASS.

- [ ] **Step 2: Move `ResponseBodyLimitCollector`**

Move the complete `final class ResponseBodyLimitCollector` into `ResponseBodyLimitCollector.swift`.

Move this helper with it if still used only by collector:

```swift
private extension Int {
    func safelyAdding(_ other: Int) -> Int {
        let result = addingReportingOverflow(other)
        return result.overflow ? Int.max : result.partialValue
    }
}
```

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSession(DataResponseStopsWhenResponseBodyLimitIsExceeded|UploadResponseStopsWhenResponseBodyLimitIsExceeded)'
```

Expected: PASS.

- [ ] **Step 3: Move safety delegates**

Move `SafeRedirectCompositeDelegate` and `DefaultSafeRedirectDelegate` into `URLSessionSafetyDelegates.swift`.

Keep `DefaultSafeRedirectDelegate.isNonCacheable(_:)` internal to the file unless tests require broader visibility.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/test(URLSessionDelegatePreventsCaching|SameOriginRedirectPreservesNonCacheableMarker|CustomSessionPublicAPIDoesNotExposeDelegateInjection)'
```

Expected: PASS.

- [ ] **Step 4: Move upload progress code**

Move `UploadProgressReporter`, `UploadBody.expectedBytes`, and any remaining upload progress support types into `UploadProgressReporter.swift`.

Do not reintroduce `UploadTaskState`.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testUpload(ProgressReporter|DataProgressCallback|FileProgressCallback|WithProgress|FileWithProgress|DataBodyReaches|FileBodyReaches)'
```

Expected: PASS.

- [ ] **Step 5: Add source organization guard**

Add or update a source test to assert `NetworkSession.swift` no longer contains:

```swift
"final class URLSessionDelegateRouter"
"final class ResponseBodyLimitCollector"
"final class SafeRedirectCompositeDelegate"
"final class UploadProgressReporter"
"uploadWithProgress("
"uploadRawSession("
```

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkSessionSourceDoesNotContainMovedPrivateImplementations
```

Expected: PASS.

- [ ] **Step 6: Run package tests and commit Task 5**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: PASS.

Commit:

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/NetworkSession.swift Sources/MavioNetwork/Session/URLSessionDelegateRouter.swift Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift Sources/MavioNetwork/Session/URLSessionSafetyDelegates.swift Sources/MavioNetwork/Session/UploadProgressReporter.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: split urlsession network internals"
```

## Task 6: Parent Integration And Final Verification

**Files:**
- Modify: `Packages/MavioNetwork` gitlink in parent repository.
- Modify: app tests only if new package API requires a test helper update.

- [ ] **Step 1: Run full nested package verification**

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all tests pass.

- [ ] **Step 2: Run app build-for-testing**

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 3: Run source scans**

```bash
rg -n "uploadWithProgress|uploadRawSession|uploadRawSessionTask|resumeUploadContinuation|UploadTaskState" Packages/MavioNetwork/Sources/MavioNetwork
rg -n "data\\(for request: URLRequest\\) async throws|upload\\(\\s*for request: URLRequest,\\s*body: UploadBody,\\s*progress:" Packages/MavioNetwork/Sources/MavioNetwork Mavio MavioTests Packages/MavioNetwork/Tests
```

Expected:

- First command returns no production matches.
- Second command returns no old protocol requirement/conformer implementation matches, except harmless prose if any.

- [ ] **Step 4: Dispatch final multi-agent review**

Ask reviewers to check:

- API contract and compile probe.
- sensitive external header cache marker.
- managed-only upload path and absence of raw completion-handler fallback.
- token refresh commit-point cancellation invariant.
- terminal `401` body-limit semantics.
- file split did not change behavior.

All P0/P1/P2 findings must be fixed or explicitly rejected with evidence.

- [ ] **Step 5: Commit parent gitlink update**

```bash
git add Packages/MavioNetwork MavioTests/NetworkWiringTests.swift
git commit -m "chore: integrate network follow-up remediation"
```

If `MavioTests/NetworkWiringTests.swift` is unchanged, omit it from `git add`.

- [ ] **Step 6: Final status check**

```bash
git status --short
git -C Packages/MavioNetwork status --short
```

Expected: both clean.

## Self-review Checklist

- Every accepted spec decision maps to at least one task.
- No task restores old `NetworkSession` protocol requirements.
- Raw upload completion-handler fallback is deleted, not merely documented.
- Terminal `401` and first refreshable `401` tests both exist so the exemption remains narrow.
- Functional fixes are committed before mechanical file split.
- Final verification includes package tests, app build-for-testing, source scans, and multi-agent review.
