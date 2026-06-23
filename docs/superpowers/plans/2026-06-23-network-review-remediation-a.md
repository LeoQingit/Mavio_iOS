# Network Review Remediation A Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix phase A review findings for auth API boundaries, body metadata, upload size correctness, transport API exposure, and test safety nets before the larger endpoint pipeline refactor.

**Architecture:** Keep production behavior stable while moving risky seams behind package-owned APIs. Add behavior and compile-contract tests first where possible, then make the smallest implementation changes that satisfy those tests. Leave full endpoint pipeline objectification for phase B.

**Tech Stack:** Swift 5.10, Swift Package Manager, XCTest, Xcode iOS Simulator build-for-testing, MavioNetwork local Swift package.

---

## File Map

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`: add public closure-backed auth coordinator API and keep refresh internals package-owned.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`: align refresh-flight cancellation semantics and expose only the public seam needed by the new coordinator.
- Modify `Mavio/Networking/AppAuthSessionCoordinator.swift`: remove production SPI import and turn it into a thin public-API adapter.
- Modify `MavioTests/NetworkWiringTests.swift`: update auth coordinator, upload request, app visibility, and request factory tests.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`: carry retained body metadata internally.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`: propagate collected body metadata and classify missing upload files as `fileNotFound`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`: add internal `RetainedResponseBody` initializer for retained data plus original byte count.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`: consume body metadata, weak-capture progress relay, and adapt transport API visibility.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`: add host allowlist factory and document DNS rebinding boundary.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift`: document or mark unsafe custom cache/cookie configuration.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`: remove ordinary public `networkSession:` initializer and keep testing/internal injection only.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`: move `NetworkSession` out of ordinary public API.
- Modify `Mavio/Requests/GeminiUploadRequests.swift`: derive direct file upload size from file attributes and validate init sizes.
- Modify `Mavio/Requests/GCSRequests.swift`: validate range size.
- Modify `Mavio/Requests/UploadURLValidator.swift`: use or support allowlist destination factory if needed.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`: add body-limit propagation tests and update stubs to record limits.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`: update body metadata assertions for truncated exempt responses.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`: add retained body metadata unit tests.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`: replace public custom transport positive probe with managed-path positive and custom-transport negative probes.
- Delete `Packages/MavioNetwork/Sources/MavioNetwork/MavioNetwork.swift` if builds still pass.

---

### Task 1: Replace App SPI Auth Refresh Seam With Public Coordinator

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing app SPI guard test**

Add or update a production-source scan test in `MavioTests/NetworkWiringTests.swift`:

```swift
func testProductionAppNetworkingDoesNotImportAuthSessionRefreshLoadingSPI() throws {
    let networkingDirectory = repositoryRoot()
        .appendingPathComponent("Mavio/Networking", isDirectory: true)
    let source = try sourceFiles(under: networkingDirectory)
        .map { try String(contentsOf: $0, encoding: .utf8) }
        .joined(separator: "\n")

    XCTAssertFalse(source.contains("@_spi(AuthSessionRefreshLoading)"))
    XCTAssertFalse(source.contains("TokenRefreshFlightError"))
    XCTAssertFalse(source.contains("refreshFlight(using:"))
}
```

If `repositoryRoot()` or `sourceFiles(under:)` does not exist in this test file, add local helpers equivalent to the existing package test helpers:

```swift
private func repositoryRoot() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

private func sourceFiles(under directory: URL) throws -> [URL] {
    let enumerator = FileManager.default.enumerator(
        at: directory,
        includingPropertiesForKeys: [.isRegularFileKey]
    )
    return try (enumerator?.compactMap { item in
        guard let url = item as? URL, url.pathExtension == "swift" else {
            return nil
        }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey])
        return values.isRegularFile == true ? url : nil
    } ?? [])
}
```

- [ ] **Step 2: Run the failing test**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: fail because `Mavio/Networking/AppAuthSessionCoordinator.swift` still imports `@_spi(AuthSessionRefreshLoading)` and references `TokenRefreshFlightError` / `refreshFlight`.

- [ ] **Step 3: Add public package coordinator**

In `AuthSessionCoordinating.swift`, add a public closure-backed coordinator. Use names exactly unless existing code requires a more idiomatic adjustment:

```swift
public struct AuthSessionRefreshCallbacks: Sendable {
    public let currentAccessToken: @Sendable () async -> String?
    public let isAccessTokenNearlyExpired: @Sendable () async -> Bool
    public let loadRefreshedSession: @Sendable () async throws -> AuthSessionRefreshResult
    public let commitRefreshedSession: @Sendable (AuthSessionRefreshResult) async throws -> Void
    public let handleRefreshFailure: @Sendable () async -> Void

    public init(
        currentAccessToken: @escaping @Sendable () async -> String?,
        isAccessTokenNearlyExpired: @escaping @Sendable () async -> Bool,
        loadRefreshedSession: @escaping @Sendable () async throws -> AuthSessionRefreshResult,
        commitRefreshedSession: @escaping @Sendable (AuthSessionRefreshResult) async throws -> Void,
        handleRefreshFailure: @escaping @Sendable () async -> Void
    ) {
        self.currentAccessToken = currentAccessToken
        self.isAccessTokenNearlyExpired = isAccessTokenNearlyExpired
        self.loadRefreshedSession = loadRefreshedSession
        self.commitRefreshedSession = commitRefreshedSession
        self.handleRefreshFailure = handleRefreshFailure
    }
}

public actor CoordinatedAuthSession: AuthSessionRefreshing, AuthSessionRefreshLoading {
    private let callbacks: AuthSessionRefreshCallbacks
    private let refreshCoordinator: TokenRefreshCoordinator
    private let refreshScope: TokenRefreshScope

    public init(
        callbacks: AuthSessionRefreshCallbacks,
        refreshCoordinator: TokenRefreshCoordinator = TokenRefreshCoordinator(),
        refreshScope: TokenRefreshScope = TokenRefreshScope()
    ) {
        self.callbacks = callbacks
        self.refreshCoordinator = refreshCoordinator
        self.refreshScope = refreshScope
    }

    public func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        var currentToken: String?
        switch policy {
        case .reuseIfValid:
            if !(await callbacks.isAccessTokenNearlyExpired()),
               let token = await callbacks.currentAccessToken(),
               !token.isEmpty {
                return .current(token)
            }
            currentToken = await callbacks.currentAccessToken()
        case .forceRefresh:
            break
        }

        do {
            let refresh = try await refreshCoordinator.refreshFlight(using: self, scope: refreshScope)
            try Task.checkCancellation()
            return .refreshed(refresh.result)
        } catch let error as TokenRefreshFlightError where policy == .reuseIfValid {
            throw AuthSessionReuseRefreshFailure(currentAccessToken: currentToken, refreshError: error)
        }
    }

    public func handleRefreshFailure() async {
        await callbacks.handleRefreshFailure()
    }

    public func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        try await callbacks.loadRefreshedSession()
    }

    public func commitRefreshedSession(_ result: AuthSessionRefreshResult) async throws {
        try await callbacks.commitRefreshedSession(result)
    }
}
```

Keep `AuthSessionRefreshLoading`, `AuthSessionReuseRefreshFailure`, and `TokenRefreshFlightError` as SPI/internal implementation details if existing package tests need them. The ordinary app production import must not use that SPI.

- [ ] **Step 4: Align post-flight cancellation**

In `TokenRefreshCoordinator.refreshFlight(using:scope:)`, ensure a successful return checks cancellation before giving callers the committed result:

```swift
let context = try await awaitFlight(flight, scope: scope)
try Task.checkCancellation()
return context
```

Apply the same pattern for both the active-flight and newly-started-flight branches. Keep commit-point behavior intact: cancellation after commit begins must not cancel the shared commit itself.

- [ ] **Step 5: Rewrite app adapter without SPI**

Replace `Mavio/Networking/AppAuthSessionCoordinator.swift` production import with ordinary `import MavioNetwork`.

Turn the actor into a wrapper around `MavioNetwork.CoordinatedAuthSession`. Preserve staged token commit:

```swift
actor AppAuthSessionCoordinator: MavioNetwork.AuthSessionRefreshing {
    private let userCore: UserCore
    private let refreshTokenLoader: @Sendable () async throws -> Token
    private let authSession: MavioNetwork.CoordinatedAuthSession
    private var mostRecentLoadedSession: (refreshID: UInt64, token: Token)?
    private var nextRefreshID: UInt64 = 0

    init(
        userCore: UserCore = .shared,
        refreshTokenLoader: @escaping @Sendable () async throws -> Token
    ) {
        self.userCore = userCore
        self.refreshTokenLoader = refreshTokenLoader
        self.authSession = MavioNetwork.CoordinatedAuthSession(callbacks: AuthSessionRefreshCallbacks(
            currentAccessToken: { [userCore] in
                await userCore.currentToken()?.token
            },
            isAccessTokenNearlyExpired: { [userCore] in
                await userCore.isTokenNearlyExpired()
            },
            loadRefreshedSession: {
                let token = try await refreshTokenLoader()
                return AuthSessionRefreshResult(accessToken: token.token)
            },
            commitRefreshedSession: { [userCore] result in
                try Task.checkCancellation()
                await userCore.update(token: Token(token: result.accessToken))
            },
            handleRefreshFailure: { [userCore] in
                await userCore.clearSession()
                await userCore.setLoginVC()
            }
        ))
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        try await authSession.accessToken(policy: policy)
    }

    func handleRefreshFailure() async {
        await authSession.handleRefreshFailure()
    }
}
```

If `Token` cannot be constructed from only `accessToken`, keep the app actor as the closure owner and use `AuthSessionRefreshResult.refreshID` to match `mostRecentLoadedSession`. In that variant, closures call private actor methods:

```swift
loadRefreshedSession: { [weak self] in
    guard let self else { throw CancellationError() }
    return try await self.loadRefreshedSession()
},
commitRefreshedSession: { [weak self] result in
    guard let self else { throw CancellationError() }
    try await self.commitRefreshedSession(result)
}
```

The final file must not import SPI and must not mention `TokenRefreshFlightError`.

- [ ] **Step 6: Update auth tests**

Update `MavioTests/NetworkWiringTests.swift` tests that currently call `loadRefreshedSession()` / `commitRefreshedSession(_:)` directly on `AppAuthSessionCoordinator`. Move low-level staged commit tests to package tests for `CoordinatedAuthSession`, or test app behavior through `accessToken(policy:)`.

Add package tests in `TokenRefreshCoordinatorTests.swift` or a new `CoordinatedAuthSessionTests.swift`:

```swift
func testCoordinatedAuthSessionReusesCurrentTokenWhenValid() async throws
func testCoordinatedAuthSessionStagesRefreshAndCommitsOnce() async throws
func testCoordinatedAuthSessionReuseFailureCarriesCurrentToken() async throws
func testCoordinatedAuthSessionRefreshFailureNotifiesOnce() async throws
func testCoordinatedAuthSessionChecksCancellationAfterFlightReturns() async throws
```

- [ ] **Step 7: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'TokenRefreshCoordinatorTests|CoordinatedAuthSessionTests|EndpointModelTests/testAuthSessionPublicSurfaceUsesSingleTokenAccessOperation'
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: all selected package tests pass and app build-for-testing succeeds.

- [ ] **Step 8: Commit**

```bash
git -C Packages/MavioNetwork status --short
git status --short
git -C Packages/MavioNetwork add Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift Tests/MavioNetworkTests
git -C Packages/MavioNetwork commit -m "fix: expose coordinated auth session without app spi"
git add Mavio/Networking/AppAuthSessionCoordinator.swift MavioTests/NetworkWiringTests.swift Packages/MavioNetwork
git commit -m "fix: remove app auth refresh spi dependency"
```

---

### Task 2: Preserve Accurate Retained Response Body Metadata

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`

- [ ] **Step 1: Write failing metadata tests**

Add a unit test in `NetworkErrorBackendTests.swift`:

```swift
func testRetainedResponseBodyCanRepresentTruncatedObservedByteCount() {
    let retained = Data(repeating: UInt8(ascii: "x"), count: NetworkError.maxRetainedBodyBytes)
    let body = RetainedResponseBody(
        retainedData: retained,
        originalByteCount: NetworkError.maxRetainedBodyBytes + 17
    )

    XCTAssertEqual(body.data.count, NetworkError.maxRetainedBodyBytes)
    XCTAssertEqual(body.originalByteCount, NetworkError.maxRetainedBodyBytes + 17)
    XCTAssertTrue(body.isTruncated)
}
```

Add an integration test in `EndpointAuthPolicyTests.swift` using the existing streaming unauthorized server pattern:

```swift
func testRetriedUnauthorizedStreamingBodyReportsObservedBytesWhenRetainedBodyIsCapped() async throws {
    let observedSize = NetworkError.maxRetainedBodyBytes + 1024
    let body = Data(repeating: UInt8(ascii: "u"), count: observedSize)
    // Build a refreshable endpoint with responseBodyLimit greater than observedSize.
    // First response triggers refresh/replay; terminal 401 returns body.
    // Assert diagnostic summary contains:
    // retainedBodyBytes=262144
    // originalBodyBytes=\(observedSize)
    // bodyTruncated=true
}
```

Use the existing unauthorized retry helpers in `EndpointAuthPolicyTests.swift`; do not introduce a new network server if an existing URLProtocol/server helper already covers streaming bodies.

- [ ] **Step 2: Run tests to verify failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests/testRetainedResponseBodyCanRepresentTruncatedObservedByteCount|EndpointAuthPolicyTests/testRetriedUnauthorizedStreamingBodyReportsObservedBytesWhenRetainedBodyIsCapped'
```

Expected: fail because `RetainedResponseBody(retainedData:originalByteCount:)` does not exist and/or diagnostics under-report original bytes.

- [ ] **Step 3: Add internal retained body initializer**

In `NetworkError.swift`, add an internal initializer to `RetainedResponseBody`:

```swift
init(retainedData: Data, originalByteCount: Int) {
    let boundedOriginalByteCount = max(originalByteCount, retainedData.count)
    self.data = NetworkError.retainedBodyData(retainedData)
    self.originalByteCount = boundedOriginalByteCount
}
```

If `data` or `originalByteCount` are currently `let private`, adjust access only as much as needed inside the same file. Keep `data` non-public as existing tests require.

- [ ] **Step 4: Add internal collected body type**

In `ResponseBodyLimitCollector.swift`, add:

```swift
struct CollectedHTTPBody: Sendable, Equatable {
    let retainedData: Data
    let observedByteCount: Int

    var retainedResponseBody: RetainedResponseBody {
        RetainedResponseBody(retainedData: retainedData, originalByteCount: observedByteCount)
    }
}
```

Change collector success continuation from `(Data, HTTPURLResponse)` to `(CollectedHTTPBody, HTTPURLResponse)` internally.

- [ ] **Step 5: Return observed metadata from collector**

In `completeFromTaskCompletion(_:)`, return:

```swift
return .success((CollectedHTTPBody(
    retainedData: data,
    observedByteCount: observedByteCount
), response))
```

In exempt status paths, keep retaining only up to `NetworkError.maxRetainedBodyBytes`, but keep incrementing `observedByteCount` for every chunk until completion or terminal limit failure.

For `ResponseBodyLimitExceededHTTPError`, change `retainedBody: Data` to `retainedBody: CollectedHTTPBody` or add `observedByteCount` so the terminal error also preserves true byte counts.

- [ ] **Step 6: Adapt URLSessionNetworkSession public return type**

Keep the `NetworkSession.data(for:responseBodyLimit:) -> (Data, HTTPURLResponse)` protocol behavior by mapping collected bodies back to retained data at the boundary:

```swift
let (body, response) = try await collector.collect(
    register: { collector in
        try makeDataTask(for: request, collector: collector)
    },
    unregister: { task in
        delegateRouter?.unregisterCollector(for: task)
    }
)
return (body.retainedData, response)
```

For internal terminal/HTTP failure handling in `NetworkClient+EndpointPipeline.swift`, use `CollectedHTTPBody.retainedResponseBody` when constructing `UnauthorizedFailureBody` or `NetworkError.fromHTTPFailure`.

Add an overload:

```swift
private struct UnauthorizedFailureBody: Sendable {
    init(body: CollectedHTTPBody) {
        backend = NetworkError.decodeBackendError(from: body.retainedData)
        retainedBody = body.retainedResponseBody
    }
}
```

- [ ] **Step 7: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests|EndpointAuthPolicyTests'
```

Expected: all focused tests pass.

- [ ] **Step 8: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift Sources/MavioNetwork/Session/NetworkSession.swift Sources/MavioNetwork/Core/NetworkError.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift Tests/MavioNetworkTests/NetworkErrorBackendTests.swift
git -C Packages/MavioNetwork commit -m "fix: preserve observed response body metadata"
git add Packages/MavioNetwork
git commit -m "chore: integrate response body metadata fix"
```

---

### Task 3: Derive Upload File Size and Classify Missing Files

**Files:**
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Modify: `Mavio/Requests/GCSRequests.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing request factory tests**

Update `testGeminiDirectFileUploadThrowingFactoryUsesUploadFileTask` in `MavioTests/NetworkWiringTests.swift` to create a real temporary file:

```swift
let fileURL = FileManager.default.temporaryDirectory
    .appendingPathComponent(UUID().uuidString)
try Data(repeating: 7, count: 987).write(to: fileURL)
defer { try? FileManager.default.removeItem(at: fileURL) }

let endpoint = try GeminiUploadEndpoints.directFileUpload(
    uploadURL: uploadURL,
    fileURL: fileURL
)

XCTAssertEqual(endpoint.headers["Content-Length"], "987")
```

Add tests:

```swift
func testGeminiDirectFileUploadRejectsMissingLocalFile() throws
func testGeminiInitRejectsNegativeFileSize() throws
func testGeminiForwardedInitRejectsNegativeFileSize() throws
func testGCSCheckUploadRangeRejectsNegativeSize() throws
```

Assert `NetworkError.fileNotFound` for missing file and `NetworkError.invalidRequest` for negative sizes.

- [ ] **Step 2: Write failing network session file-not-found test**

Update `NetworkPipelineTests.testURLSessionUploadFileWithMissingFileReportsProgressThenRequestFailed` to expect:

```swift
} catch NetworkError.fileNotFound(let path) {
    XCTAssertEqual(path, missingFileURL.path)
}
```

Keep assertions that progress starts at `0`, does not reach `1`, and no URLProtocol request starts.

- [ ] **Step 3: Run failing tests**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadFileWithMissingFileReportsProgressThenRequestFailed
```

Expected: app build fails because factory signatures still require `fileSize`; package test fails because missing file is still wrapped as `requestFailed`.

- [ ] **Step 4: Implement size validation and derivation**

In `GeminiUploadRequests.swift`:

```swift
public static func directInit(
    apiKey: String,
    fileSize: Int,
    mimeType: String,
    displayName: String
) throws -> Endpoint<GeminiUploadInitResponse> {
    try validateNonNegativeFileSize(fileSize)
    return Endpoint(
        destination: .external(try ExternalDestination.https(URL(string: GeminiUploadConfig.uploadBaseURL)!)),
        method: .post,
        headers: initHeaders(fileSize: fileSize, mimeType: mimeType).merging([
            "x-goog-api-key": apiKey
        ]) { _, new in new },
        task: .body(.json(GeminiUploadInitRequestBody(
            file: GeminiFileInfo(displayName: displayName)
        ))),
        responseDecoder: uploadHeaderDecoder()
    )
}

public static func forwardedInit(
    path: MavioPath,
    fileSize: Int,
    mimeType: String,
    displayName: String,
    auth: MavioAuthPolicy = .refreshable
) throws -> Endpoint<GeminiUploadInitResponse> {
    try validateNonNegativeFileSize(fileSize)
    return Endpoint(
        destination: .mavio(path: path, auth: auth),
        method: .post,
        headers: initHeaders(fileSize: fileSize, mimeType: mimeType),
        task: .body(.json(GeminiUploadInitRequestBody(
            file: GeminiFileInfo(displayName: displayName)
        ))),
        responseDecoder: uploadHeaderDecoder()
    )
}

public static func directFileUpload(
    uploadURL: URL,
    fileURL: URL
) throws -> Endpoint<GeminiFileUploadResponse> {
    try GeminiUploadURLValidator.validate(uploadURL)
    let fileSize = try localFileSize(at: fileURL)
    return makeDirectFileUpload(
        uploadURL: uploadURL,
        contentLength: fileSize,
        task: .uploadFile(fileURL)
    )
}

private static func validateNonNegativeFileSize(_ fileSize: Int) throws {
    guard fileSize >= 0 else {
        throw NetworkError.invalidRequest(reason: "Upload file size must be non-negative.")
    }
}

private static func localFileSize(at fileURL: URL) throws -> Int {
    let attributes: [FileAttributeKey: Any]
    do {
        attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
    } catch {
        throw NetworkError.fileNotFound(fileURL.path)
    }
    guard let fileType = attributes[.type] as? FileAttributeType,
          fileType == .typeRegular else {
        throw NetworkError.invalidRequest(reason: "Upload file must be a regular file.")
    }
    guard let size = attributes[.size] as? NSNumber else {
        throw NetworkError.invalidRequest(reason: "Upload file size is unavailable.")
    }
    let unsignedSize = size.uint64Value
    guard unsignedSize <= UInt64(Int.max) else {
        throw NetworkError.invalidRequest(reason: "Upload file size exceeds supported range.")
    }
    return Int(unsignedSize)
}
```

In `GCSRequests.swift`, validate `size >= 0` before building headers:

```swift
guard size >= 0 else {
    throw NetworkError.invalidRequest(reason: "Upload size must be non-negative.")
}
```

- [ ] **Step 5: Implement file-not-found classification in URLSession upload**

In `URLSessionNetworkSession.upload` file-body path, before creating the upload task:

```swift
guard FileManager.default.fileExists(atPath: fileURL.path) else {
    reporter?.report(totalBytesSent: 0, totalBytesExpectedToSend: 0)
    throw NetworkError.fileNotFound(fileURL.path)
}
```

Keep cancellation checks before file validation for pre-cancelled tasks so cancellation remains dominant.

- [ ] **Step 6: Update callers/tests for throwing init factories**

Update every call to `GeminiUploadEndpoints.directInit` and `forwardedInit` in app tests to use `try`.

Update direct file upload calls to remove `fileSize:` and use real temp files where the test needs a valid endpoint.

- [ ] **Step 7: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadFileWithMissingFileReportsProgressThenRequestFailed
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: both pass.

- [ ] **Step 8: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: classify missing upload files"
git add Mavio/Requests/GeminiUploadRequests.swift Mavio/Requests/GCSRequests.swift MavioTests/NetworkWiringTests.swift Packages/MavioNetwork
git commit -m "fix: derive upload file sizes from local files"
```

---

### Task 4: Close Ordinary Public Custom Transport Injection

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Replace positive external conformer compile probe with negative probe**

In `EndpointModelTests.testEndpointPublicStoredPropertiesAreImmutableForPackageConsumers`, remove the block that expects external `NetworkSession` conformance to compile.

Add a negative compile probe:

```swift
let customTransportProbe = """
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
        (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
"""

try customTransportProbe.write(to: sourceDirectory.appendingPathComponent("main.swift"), atomically: true, encoding: .utf8)
let customTransportResult = try runSwiftBuild(packagePath: temporaryDirectory, scratchPath: temporaryDirectory.appendingPathComponent(".build", isDirectory: true))
XCTAssertNotEqual(customTransportResult.exitCode, 0)
```

Add a positive managed path probe:

```swift
let managedProbe = """
import Foundation
import MavioNetwork

let environment = try NetworkEnvironment(baseURL: URL(string: "https://api.example.test")!, isDebug: false)
let session = URLSessionNetworkSession.makeCustomSession()
let client = NetworkClient(
    environment: environment,
    authSession: nil,
    deviceInfo: StaticDeviceInfoProvider(
        appId: "app",
        appVersion: "1",
        osName: "iOS",
        osVersion: "17",
        deviceModel: "iPhone"
    ),
    managedSession: session
)
_ = client
"""
```

Expected positive build exit code `0`.

- [ ] **Step 2: Run failing compile probe**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointModelTests/testEndpointPublicStoredPropertiesAreImmutableForPackageConsumers
```

Expected: negative custom transport probe still compiles until API visibility is reduced.

- [ ] **Step 3: Move `NetworkSession` out of ordinary public API**

In `NetworkSession.swift`, change:

```swift
public protocol NetworkSession: Sendable
```

to one of these, preferring internal if app tests can be moved to managed sessions:

```swift
protocol NetworkSession: Sendable
```

If app tests still require stubs from outside the package target, use testing SPI:

```swift
@_spi(Testing)
public protocol NetworkSession: Sendable
```

Apply the same visibility rule to any extension that exposes `NetworkSession`.

- [ ] **Step 4: Remove ordinary public custom transport initializer**

In `NetworkClient.swift`, remove or reduce visibility of:

```swift
public init(
    environment: NetworkEnvironment,
    authSession: (any AuthSessionRefreshing)?,
    deviceInfo: any DeviceInfoProviding,
    logger: any NetworkLogging = NoopNetworkLogger(),
    jsonEncoderFactory: JSONEncoderFactory = .default,
    networkSession: any NetworkSession
)
```

Keep an internal initializer for package tests:

```swift
init(
    environment: NetworkEnvironment,
    authSession: (any AuthSessionRefreshing)?,
    deviceInfo: any DeviceInfoProviding,
    logger: any NetworkLogging = NoopNetworkLogger(),
    jsonEncoderFactory: JSONEncoderFactory = .default,
    networkSession: any NetworkSession
)
```

If app tests require injection, add a SPI testing initializer instead of ordinary public:

```swift
@_spi(Testing)
public init(
    environment: NetworkEnvironment,
    authSession: (any AuthSessionRefreshing)?,
    deviceInfo: any DeviceInfoProviding,
    logger: any NetworkLogging = NoopNetworkLogger(),
    jsonEncoderFactory: JSONEncoderFactory = .default,
    testingNetworkSession networkSession: any NetworkSession
)
```

Do not expose this initializer in normal `import MavioNetwork`.

- [ ] **Step 5: Update tests to avoid ordinary public transport injection**

For package tests, internal `@testable import MavioNetwork` can keep using `NetworkSession` stubs.

For `MavioTests/NetworkWiringTests.swift`, prefer managed URLProtocol-backed sessions where practical. If not practical for a narrow test, import `@_spi(Testing) @testable import MavioNetwork` and call the SPI testing initializer explicitly. Name it `testingNetworkSession:` so accidental production use is obvious.

- [ ] **Step 6: Add public API source guard**

In `NetworkPipelineTests.swift`, update API surface source tests:

```swift
XCTAssertFalse(source.contains("public protocol NetworkSession"))
XCTAssertFalse(networkClientSource().contains("public init(") && networkClientSource().contains("networkSession: any NetworkSession"))
```

Keep this as a secondary guard; the compile probe is the primary contract test.

- [ ] **Step 7: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests|NetworkPipelineTests/testURLSessionNetworkSessionInitializerSurfaceHasNoSharedDefaultOrIgnoredDebugFlag'
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: compile probes pass and app build succeeds.

- [ ] **Step 8: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Session/NetworkSession.swift Sources/MavioNetwork/Core/NetworkClient.swift Tests/MavioNetworkTests/EndpointModelTests.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "fix: hide custom transport injection from public api"
git add MavioTests/NetworkWiringTests.swift Packages/MavioNetwork
git commit -m "test: update app networking tests for managed transport api"
```

---

### Task 5: Add Response Body Limit Propagation Safety Nets

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift` only if tests expose a bug.

- [ ] **Step 1: Update stub sessions to record limits**

In `NetworkPipelineTests.swift`, update `StubNetworkSession`, `ScriptedNetworkSession`, and upload-specific stubs as needed:

```swift
private actor StubNetworkSession: NetworkSession {
    private(set) var receivedDataLimits: [ResponseBodyLimit] = []
    private(set) var receivedUploadLimits: [ResponseBodyLimit] = []

    // Insert `receivedDataLimits.append(responseBodyLimit)` as the first
    // statement in the existing `data(for:responseBodyLimit:)` method, before
    // returning the configured stub response.

    // Insert `receivedUploadLimits.append(responseBodyLimit)` as the first
    // statement in the existing `upload(for:body:responseBodyLimit:progress:)`
    // method, before invoking progress and returning the configured stub response.
}
```

Add accessors if actor isolation requires them:

```swift
func dataLimits() -> [ResponseBodyLimit] { receivedDataLimits }
func uploadLimits() -> [ResponseBodyLimit] { receivedUploadLimits }
```

- [ ] **Step 2: Add stub propagation tests**

Add tests:

```swift
func testEndpointResponseBodyLimitIsPassedToDataTransport() async throws {
    let session = StubNetworkSession(dataResponse: response(status: .ok, data: Data()))
    let client = makeClient(session: session)
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://limit.example.test/data")!),
        method: .get,
        responseBodyLimit: .bytes(5),
        responseDecoder: .rawData
    )

    _ = try await client.send(endpoint)
    XCTAssertEqual(await session.dataLimits(), [.bytes(5)])
}
```

Add equivalent upload data and upload file tests:

```swift
func testEndpointResponseBodyLimitIsPassedToUploadDataTransport() async throws
func testEndpointResponseBodyLimitIsPassedToUploadFileTransport() async throws
```

- [ ] **Step 3: Add real `NetworkClient.send` streaming data test**

Add a real transport test near existing `StreamingResponseBodyServer` tests:

```swift
func testNetworkClientSendStopsStreamingDataAtEndpointResponseBodyLimit() async throws {
    let server = try StreamingResponseBodyServer(
        chunks: [
            Data(repeating: UInt8(ascii: "a"), count: 3),
            Data(repeating: UInt8(ascii: "b"), count: 3),
            Data(repeating: UInt8(ascii: "c"), count: 3)
        ],
        status: .ok
    )
    defer { server.stop() }
    let sessionOwner = URLSessionNetworkSession.makeCustomSession()
    defer { sessionOwner.invalidateAndCancel() }
    let client = makeClient(session: URLSessionNetworkSession(managedSession: sessionOwner))
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(server.url(path: "/data")),
        method: .get,
        responseBodyLimit: .bytes(5),
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected responseTooLarge")
    } catch NetworkError.responseTooLarge(let byteCount, let limit) {
        XCTAssertGreaterThan(byteCount, limit)
        XCTAssertEqual(limit, 5)
    }
}
```

- [ ] **Step 4: Run tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testEndpointResponseBodyLimitIsPassedTo|NetworkPipelineTests/testNetworkClientSendStopsStreamingDataAtEndpointResponseBodyLimit'
```

Expected: tests pass if production code already propagates limits; if not, they fail and identify the missing branch.

- [ ] **Step 5: Fix propagation only if needed**

If tests fail, inspect `NetworkClient+EndpointPipeline.swift` around transport calls and ensure both data and upload use:

```swift
responseBodyLimit: endpoint.responseBodyLimit
```

Do not change retry, auth, or logging behavior in this task.

- [ ] **Step 6: Run focused suite**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: all `NetworkPipelineTests` pass.

- [ ] **Step 7: Commit**

```bash
git -C Packages/MavioNetwork add Tests/MavioNetworkTests/NetworkPipelineTests.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift
git -C Packages/MavioNetwork commit -m "test: cover endpoint response body limit propagation"
git add Packages/MavioNetwork
git commit -m "chore: integrate response body limit propagation tests"
```

---

### Task 6: P3 API, Lifecycle, and Cleanup Items

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Mavio/Networking/AppDeviceInfoProvider.swift`
- Modify: `Mavio/Networking/AppNetworkEnvironmentProvider.swift`
- Modify: `Mavio/Networking/AppNetworkLogger.swift`
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Delete: `Packages/MavioNetwork/Sources/MavioNetwork/MavioNetwork.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Add allowlist destination tests**

In `EndpointModelTests.swift`, add:

```swift
func testExternalDestinationAllowsExplicitHostAllowlist() throws {
    let url = URL(string: "https://storage.googleapis.com/upload/session")!
    let destination = try ExternalDestination.https(url, allowedHosts: ["storage.googleapis.com"])
    XCTAssertEqual(destination.url, url)
}

func testExternalDestinationRejectsHostsOutsideExplicitAllowlist() throws {
    let url = URL(string: "https://storage.googleapis.com.evil.example/upload/session")!
    XCTAssertThrowsError(try ExternalDestination.https(url, allowedHosts: ["storage.googleapis.com"])) { error in
        guard case NetworkError.invalidURL = error else {
            return XCTFail("Expected invalidURL, got \(error)")
        }
    }
}
```

- [ ] **Step 2: Implement allowlist API and documentation**

In `NetworkDestination.swift`, add public API:

```swift
public static func https(
    _ url: URL,
    allowedHosts: some Collection<String>
) throws -> ExternalDestination {
    guard let host = url.host(percentEncoded: false)?.lowercased(),
          allowedHosts.map({ $0.lowercased() }).contains(host) else {
        throw NetworkError.invalidURL
    }
    return try https(url)
}
```

Add doc comment to generic `https(_:)`:

```swift
/// Validates HTTPS scheme and rejects unsafe literal hosts.
/// This does not resolve DNS and is not DNS rebinding protection.
/// For product-owned external endpoints, prefer `https(_:allowedHosts:)`.
```

Update Gemini/GCS upload validators to use the allowlist overload.

- [ ] **Step 3: Document unsafe cache/cookie customization**

In `SessionConfiguration.swift`, add doc comments to the public initializer and cookie/cache properties:

```swift
/// Advanced initializer. Passing disk-backed caches or shared cookie storage
/// can persist response data or cross-contaminate requests. Production Mavio
/// traffic should prefer the provided presets unless a caller has a documented
/// storage policy.
```

Do not change safe defaults.

- [ ] **Step 4: Weak capture progress relay**

In `NetworkClient+EndpointPipeline.swift`, update `NetworkProgressRelay.emit`:

```swift
if let queue {
    queue.async { [weak self] in
        self?.emitIfActive(value)
    }
} else {
    emitIfActive(value)
}
```

Run the existing progress tests after this change.

- [ ] **Step 5: Lower app-local wiring visibility**

In these files, change `public` to internal where no external module needs the type:

- `Mavio/Networking/AppAuthSessionCoordinator.swift`
- `Mavio/Networking/AppDeviceInfoProvider.swift`
- `Mavio/Networking/AppNetworkEnvironmentProvider.swift`
- `Mavio/Networking/AppNetworkLogger.swift`

Keep `MavioAPIClient` public if it is the intended facade. Because app tests use `@testable`, they can still access internal types.

- [ ] **Step 6: Delete empty package file**

Delete:

```bash
rm Packages/MavioNetwork/Sources/MavioNetwork/MavioNetwork.swift
```

Use `apply_patch` delete or `git rm` during execution. Confirm package still builds.

- [ ] **Step 7: Add cleanup guards**

Add tests/source guards:

```swift
func testPackageDoesNotContainEmptyMavioNetworkSourceFile() throws {
    XCTAssertFalse(packageSourceExists(named: "MavioNetwork.swift", folder: ""))
}
```

In `MavioTests/NetworkWiringTests.swift`, add:

```swift
func testAppNetworkingImplementationTypesAreInternalByDefault() throws {
    let files = [
        "AppAuthSessionCoordinator.swift",
        "AppDeviceInfoProvider.swift",
        "AppNetworkEnvironmentProvider.swift",
        "AppNetworkLogger.swift"
    ]
    for file in files {
        let source = try appNetworkingSource(named: file)
        XCTAssertFalse(source.contains("public actor AppAuthSessionCoordinator"))
        XCTAssertFalse(source.contains("public struct AppDeviceInfoProvider"))
        XCTAssertFalse(source.contains("public enum AppNetworkEnvironmentProvider"))
        XCTAssertFalse(source.contains("public struct AppNetworkLogger"))
    }
}
```

- [ ] **Step 8: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests|NetworkPipelineTests/testUploadProgressReporter'
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: all pass.

- [ ] **Step 9: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkDestination.swift Sources/MavioNetwork/Session/SessionConfiguration.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/EndpointModelTests.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork rm Sources/MavioNetwork/MavioNetwork.swift
git -C Packages/MavioNetwork commit -m "chore: tighten network api cleanup"
git add Mavio/Networking Mavio/Requests MavioTests/NetworkWiringTests.swift Packages/MavioNetwork
git commit -m "chore: tighten app networking visibility and external upload validation"
```

---

### Task 7: Final Verification and Review

**Files:**
- No planned code edits.
- Verify all changed files and package pointer.

- [ ] **Step 1: Run source scans**

Run:

```bash
rg -n "@_spi\\(AuthSessionRefreshLoading\\)|TokenRefreshFlightError|refreshFlight\\(using:" Mavio/Networking || true
rg -n "public protocol NetworkSession|public init\\([\\s\\S]*networkSession:" Packages/MavioNetwork/Sources/MavioNetwork || true
rg -n "directFileUpload\\([^\\n]*fileSize:" Mavio MavioTests || true
```

Expected:

- no production app auth SPI matches
- no ordinary public custom transport matches
- no old Gemini direct file upload `fileSize:` call sites

- [ ] **Step 2: Run package tests**

Run:

```bash
set -o pipefail; swift test --package-path Packages/MavioNetwork 2>&1 | tee /tmp/mavio-network-phase-a-swift-test.log | tail -n 100
```

Expected: all package tests pass.

- [ ] **Step 3: Run app build-for-testing**

Run:

```bash
set -o pipefail; xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing 2>&1 | tee /tmp/mavio-phase-a-xcodebuild.log | tail -n 120
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 4: Run diff checks**

Run:

```bash
git -C Packages/MavioNetwork diff --check
git diff --check
git status --short
git -C Packages/MavioNetwork status --short
```

Expected: no whitespace errors; parent status only shows `Packages/MavioNetwork` before final integration commit; package status is clean after package commits.

- [ ] **Step 5: Dispatch final multi-agent review**

Dispatch three read-only reviewers:

1. Security/API reviewer:
   - auth SPI removal
   - public custom transport closure
   - upload URL allowlist
   - cache/cookie docs

2. Network correctness reviewer:
   - retained body metadata
   - upload size validation
   - body-limit propagation tests
   - missing file classification

3. Concurrency/lifecycle reviewer:
   - refresh cancellation semantics
   - progress relay weak capture
   - collector continuation exactly-once after metadata changes

Expected: no P0/P1/P2.

- [ ] **Step 6: Fix any review blockers**

If a reviewer reports P0/P1/P2:

1. Reproduce or inspect the cited code.
2. Add or adjust a failing test.
3. Implement the smallest fix.
4. Rerun focused tests.
5. Ask the same reviewer to re-review the fix.

Do not proceed with final integration until all P0/P1/P2 findings are closed.

- [ ] **Step 7: Commit parent package pointer**

If package commits are complete and parent status only contains the submodule/package pointer:

```bash
git add Packages/MavioNetwork
git commit -m "chore: integrate network review remediation phase a"
```

- [ ] **Step 8: Final status**

Run:

```bash
git status --short
git -C Packages/MavioNetwork status --short
git log --oneline -5
git -C Packages/MavioNetwork log --oneline -10
```

Expected: both working trees clean and latest parent commit is the phase A integration commit.

---

## Plan Self-Review

- Spec coverage: Tasks 1-6 map to every phase A requirement in `docs/superpowers/specs/2026-06-23-network-review-remediation-a-design.md`.
- Placeholder scan: no task uses placeholder language as an implementation substitute.
- Type consistency: planned names are consistent across tasks: `AuthSessionRefreshCallbacks`, `CoordinatedAuthSession`, `CollectedHTTPBody`, `directFileUpload(uploadURL:fileURL:)`, and `testingNetworkSession` if SPI is required.
- Scope check: full endpoint pipeline objectification remains excluded and will be planned separately as phase B.
