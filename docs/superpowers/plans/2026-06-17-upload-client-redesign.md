> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# Upload Client Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the old `UploadTask` inheritance surface with a value-based `UploadRequest` and `UploadClient` API for third-party direct uploads.

**Architecture:** Uploads are modeled as one request value plus one client executor. The upload layer has no Mavio token, refresh, logout, or default-header semantics; it only executes a third-party upload URL, reports progress, applies an explicit response policy, and maps failures through `NetworkError.fromHTTPFailure`.

**Tech Stack:** Swift, Foundation `URLSession.upload`, XCTest, local Swift Package `MavioNetwork`, green host app facade in `Mavio/Networking`.

---

### Task 1: Replace Upload Tests With New Public API

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/UploadTaskFailureTests.swift`

- [ ] **Step 1: Rename the test class to `UploadClientTests` and construct uploads through `UploadClient` plus `UploadRequest`.**

Use this shape for the backend-envelope failure test:

```swift
let client = UploadClient(
    session: session,
    isDebugMode: false
)

let request = UploadRequest(
    url: uploadURL,
    method: .put,
    headers: ["Content-Type": "application/octet-stream"],
    body: .data(Data("avatar".utf8)),
    responsePolicy: .standard
)

_ = try await client.upload(request)
```

- [ ] **Step 2: Add a file-upload request test that proves `method`, `headers`, and `.file` payload are honored.**

The test must create a temporary file, use `UploadRequest(body: .file(fileURL))`, assert `request.httpMethod == "POST"`, and assert the `Content-Type` header.

- [ ] **Step 3: Keep the existing failure behavior tests on the new API.**

Expected behavior:
- Backend envelope on upload failure returns `NetworkError.backend`.
- Third-party 401 returns `NetworkError.httpStatus`, never `NetworkError.unauthorized`.
- GCS `308` with empty body succeeds only when `responsePolicy == .gcsResumableChunk`.
- GCS `308` with empty body fails when `responsePolicy == .standard`.

- [ ] **Step 4: Run the targeted tests and verify they fail because the new API does not exist yet.**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter UploadClientTests
```

Expected: compile failure for missing `UploadClient`, `UploadRequest`, `UploadBody`, or `UploadResponsePolicy`.

### Task 2: Implement Upload Request Model and Client

**Files:**
- Delete: `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadTask.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadRequest.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadClient.swift`

- [ ] **Step 1: Define the new value model.**

`UploadRequest.swift` must expose:

```swift
public struct UploadRequest: Sendable {
    public let url: URL
    public let method: HTTPMethod
    public let headers: [String: String]
    public let body: UploadBody
    public let responsePolicy: UploadResponsePolicy

    public init(
        url: URL,
        method: HTTPMethod,
        headers: [String: String] = [:],
        body: UploadBody,
        responsePolicy: UploadResponsePolicy = .standard
    )
}

public enum UploadBody: Sendable {
    case file(URL)
    case data(Data)
}

public enum UploadResponsePolicy: Sendable {
    case standard
    case gcsResumableChunk
}
```

- [ ] **Step 2: Implement `UploadClient`.**

`UploadClient` must:
- Store `session: URLSession` and `isDebugMode: Bool`.
- Provide `public func upload(_ request: UploadRequest, progress: (@Sendable (Double) -> Void)? = nil) async throws -> Data`.
- Build a `URLRequest` from `UploadRequest`.
- Execute `URLSession.upload(for:fromFile:)` for `.file` and `URLSession.upload(for:from:)` for `.data`.
- Use `UploadProgressDelegate` for progress and debug trust behavior.
- Throw `NetworkError.invalidResponse` for non-HTTP responses.
- Return data for any 2xx.
- Return empty data for `308` only when `responsePolicy == .gcsResumableChunk`.
- Throw `NetworkError.fromHTTPFailure(statusCode:data:)` for all other non-2xx responses.

- [ ] **Step 3: Run targeted tests and verify green.**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter UploadClientTests
```

Expected: all `UploadClientTests` pass.

### Task 3: Migrate NetworkClient Facade and Host Re-Exports

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadClient.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `Mavio/Networking/NetworkTypeAliases.swift`

- [ ] **Step 1: Add package-level upload facades on `MavioNetwork.NetworkClient`.**

Keep a general entry:

```swift
public func upload(
    _ request: UploadRequest,
    progressHandler: (@Sendable (Double) -> Void)? = nil,
    session: URLSession? = nil
) async throws -> Data
```

Keep convenience wrappers:

```swift
public func uploadFile(...)
public func uploadData(...)
```

Both wrappers must construct `UploadRequest` and call `upload`.

- [ ] **Step 2: Migrate the host facade.**

`Mavio/Networking/NetworkClient.swift` must expose:
- `public static func upload(_ request: UploadRequest, progressHandler:..., session:...)`
- `public static func uploadFile(...)`
- `public static func uploadData(...)`

- [ ] **Step 3: Replace old typealiases.**

Remove:

```swift
public typealias UploadTask = MavioNetwork.UploadTask
public typealias UploadFileURLTask = MavioNetwork.UploadFileURLTask
public typealias UploadDataTask = MavioNetwork.UploadDataTask
```

Add:

```swift
public typealias UploadRequest = MavioNetwork.UploadRequest
public typealias UploadBody = MavioNetwork.UploadBody
public typealias UploadResponsePolicy = MavioNetwork.UploadResponsePolicy
public typealias UploadClient = MavioNetwork.UploadClient
```

### Task 4: Full Verification and Surface Scan

**Files:**
- Verify all changed files.

- [ ] **Step 1: Confirm old upload surface is gone.**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg "UploadTask|UploadFileURLTask|UploadDataTask" Packages/MavioNetwork/Sources Mavio Packages/MavioNetwork/Tests MavioTests -n
```

Expected: no matches, except historical docs if searched globally.

- [ ] **Step 2: Run package tests.**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test
```

Expected: all tests pass.

- [ ] **Step 3: Run host Xcode tests.**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
```

Expected: `TEST SUCCEEDED`.

---

## Self-Review

- Spec coverage: The plan replaces inheritance with value request + client executor, preserves GCS `308` policy, keeps upload 401 outside Mavio auth semantics, and migrates host re-exports.
- Placeholder scan: No TODO/TBD placeholders.
- Type consistency: `UploadRequest`, `UploadBody`, `UploadResponsePolicy`, and `UploadClient` names are consistent across tasks.
