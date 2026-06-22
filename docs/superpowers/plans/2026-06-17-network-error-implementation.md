> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Error Model Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the loose `NetworkError` surface with a typed backend error model, a JSON-preserving `detail`, a Mavio-auth-only `.unauthorized` terminal state, and shared HTTP failure parsing.

**Architecture:** `BackendError` and `JSONValue` model the backend error envelope without business coupling. `NetworkError.fromHTTPFailure` maps generic HTTP failures without auth semantics; `NetworkClient+FailureHandling` owns Mavio API `401` refresh/retry and terminal `.unauthorized`. Upload tasks use the generic parser so third-party GCS `401` stays `.httpStatus`, not Mavio auth failure.

**Tech Stack:** Swift Package Manager, XCTest, Foundation `Codable`, existing `URLProtocol` stubs, Xcode iOS test scheme.

---

## File Responsibility Map

- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/JSONValue.swift`: recursive JSON value with `.int` and `.double` precision-preserving numeric cases.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`: introduce `BackendError`, `NetworkErrorModel` typealias, `.unauthorized`, `.backend`, `.httpStatus`, `fromHTTPFailure`, and stable `errorDescription`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+FailureHandling.swift`: keep 401 refresh control flow here, assemble terminal `.unauthorized`, and use `fromHTTPFailure` for non-401.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadTask.swift`: replace old `.statusCode` construction with `fromHTTPFailure`; preserve GCS `308` success special case.
- Modify `Mavio/Networking/NetworkCore.swift`: migrate `.customError` logging to `.backend` and optionally `.unauthorized`.
- Modify tests under `Packages/MavioNetwork/Tests/MavioNetworkTests`: replace `NetworkErrorModelTests` with backend error tests, extend token refresh tests, and add upload failure tests.
- Modify or add tests under `MavioTests` only if app facade behavior needs compile-time coverage.

## Phase 1: Backend Error Model and Generic Parser

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/JSONValue.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorModelTests.swift`

- [ ] **Step 1: Write failing backend error model tests**

Replace `NetworkErrorModelTests.swift` with tests covering backend decoding, JSON detail, typed detail decoding, 64-bit integer preservation, missing envelope fields fallback, and localized descriptions.

```swift
import XCTest
@testable import MavioNetwork

final class NetworkErrorModelTests: XCTestCase {
    struct MissingRequiredSignUpItemDetail: Decodable, Equatable {
        let items: [String]
    }

    struct LargeIdentifierDetail: Decodable, Equatable {
        let id: Int
    }

    func testBackendErrorDecodesArbitraryDetail() throws {
        let data = #"{"code":"MissingRequiredSignUpItem","detail":{"items":["FirstName","Email"]},"msg":"missing required sign-up items"}"#.data(using: .utf8)!

        let error = try JSONDecoder().decode(BackendError.self, from: data)

        XCTAssertEqual(error.code, "MissingRequiredSignUpItem")
        XCTAssertEqual(error.msg, "missing required sign-up items")
        XCTAssertEqual(error.detail, .object(["items": .array([.string("FirstName"), .string("Email")])]))
    }

    func testBackendErrorDecodesTypedDetail() throws {
        let data = #"{"code":"MissingRequiredSignUpItem","detail":{"items":["FirstName","Email"]},"msg":"missing required sign-up items"}"#.data(using: .utf8)!
        let error = try JSONDecoder().decode(BackendError.self, from: data)

        let detail = try error.detail(as: MissingRequiredSignUpItemDetail.self)

        XCTAssertEqual(detail, MissingRequiredSignUpItemDetail(items: ["FirstName", "Email"]))
    }

    func testJSONValuePreservesLargeIntegerDetail() throws {
        let data = #"{"code":"LargeIdentifier","detail":{"id":9223372036854775807},"msg":"large id"}"#.data(using: .utf8)!
        let error = try JSONDecoder().decode(BackendError.self, from: data)

        XCTAssertEqual(error.detail, .object(["id": .int(Int.max)]))
        XCTAssertEqual(try error.detail(as: LargeIdentifierDetail.self), LargeIdentifierDetail(id: Int.max))
    }

    func testFromHTTPFailureReturnsBackendErrorForStandardEnvelope() {
        let data = #"{"code":"MissingRequiredSignUpItem","detail":{"items":["FirstName"]},"msg":"missing"}"#.data(using: .utf8)!

        let error = NetworkError.fromHTTPFailure(statusCode: HTTPStatusCode.badRequest.rawValue, data: data)

        guard case .backend(let backend, let statusCode, let rawData) = error else {
            return XCTFail("Expected backend error")
        }
        XCTAssertEqual(backend.code, "MissingRequiredSignUpItem")
        XCTAssertEqual(statusCode, HTTPStatusCode.badRequest.rawValue)
        XCTAssertEqual(rawData, data)
    }

    func testFromHTTPFailureFallsBackWhenEnvelopeIsMissingRequiredFields() {
        let data = #"{"detail":{"items":["FirstName"]},"msg":"missing"}"#.data(using: .utf8)!

        let error = NetworkError.fromHTTPFailure(statusCode: HTTPStatusCode.badRequest.rawValue, data: data)

        guard case .httpStatus(let statusCode, let rawData) = error else {
            return XCTFail("Expected httpStatus fallback")
        }
        XCTAssertEqual(statusCode, HTTPStatusCode.badRequest.rawValue)
        XCTAssertEqual(rawData, data)
    }

    func testBackendLocalizedDescriptionUsesMessage() {
        let backend = BackendError(code: "MissingRequiredSignUpItem", detail: nil, msg: "missing required sign-up items")

        let error = NetworkError.backend(backend, statusCode: HTTPStatusCode.badRequest.rawValue, data: Data())

        XCTAssertEqual(error.localizedDescription, "missing required sign-up items")
    }
}
```

- [ ] **Step 2: Run model tests and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter NetworkErrorModelTests
```

Expected: FAIL because `BackendError`, `JSONValue`, `fromHTTPFailure`, `.backend`, and `.httpStatus` do not exist yet.

- [ ] **Step 3: Implement JSONValue, BackendError, and parser**

Implement:

```swift
public enum JSONValue: Codable, Sendable, Equatable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null
}
```

Decode order: null, object, array, bool, int, double, string. Encode each case back to a matching single value. `BackendError.detail(as:)` encodes the stored `JSONValue` and decodes the requested type.

Update `NetworkError` to include:

```swift
case unauthorized(BackendError?, data: Data)
case backend(BackendError, statusCode: Int, data: Data)
case httpStatus(statusCode: Int, data: Data)
```

Remove `.statusCode`, `.customError`, and `.tokenExpired` from the new public error surface. Add:

```swift
static func decodeBackendError(from data: Data, decoder: JSONDecoder = JSONDecoder()) -> BackendError?
public static func fromHTTPFailure(statusCode: Int, data: Data, decoder: JSONDecoder = JSONDecoder()) -> NetworkError
```

Keep:

```swift
public typealias NetworkErrorModel = BackendError
```

- [ ] **Step 4: Run model tests and verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter NetworkErrorModelTests
```

Expected: PASS.

## Phase 2: Mavio API Failure Handling and 401 Unauthorized Terminal State

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+FailureHandling.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [ ] **Step 1: Write failing request-flow tests**

Update existing tests that catch `.customError` to catch `.backend`. Add tests that terminal Mavio API 401 becomes `.unauthorized`, that 401 on retry does not surface `.backend`, and that non-401 `JWTError` remains `.backend`.

Required assertions:

```swift
guard case NetworkError.backend(let error, let statusCode, _) = caught else { XCTFail(...) }
XCTAssertEqual(error.code, "JWTError")
XCTAssertEqual(statusCode, HTTPStatusCode.forbidden.rawValue)
```

For terminal 401 after retry:

```swift
guard case NetworkError.unauthorized(let backend, let data) = caught else { XCTFail(...) }
XCTAssertEqual(backend?.code, "Unauthorized")
XCTAssertEqual(data, unauthorizedBody)
XCTAssertEqual(onRefreshFailedCallCount, 1)
```

- [ ] **Step 2: Run request-flow tests and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter TokenRefreshCoordinatorTests
```

Expected: FAIL because `.customError`/`.tokenExpired` behavior is still present.

- [ ] **Step 3: Implement Mavio API failure handling**

Refactor `handleFailure` so:

```swift
if HTTPStatusCode(rawValue: statusCode) == .unauthorized {
    return try await refreshAndRetryIfPossible(...)
}
throw NetworkError.fromHTTPFailure(statusCode: statusCode, data: data)
```

Change the 401 terminal path so it can assemble `.unauthorized(NetworkError.decodeBackendError(from: data), data: data)` while still notifying `onRefreshFailed()` once. Prefer moving terminal assembly into `handleFailure`, or pass `data` into a helper that only returns/rethrows after the 401 policy is known.

Rules:
- First 401 with refresh available: refresh and retry.
- Refresh fails: notify once, then throw `.unauthorized(decodedBackendError, data: original401Data)`.
- Retry returns 401: notify once, throw `.unauthorized(decodedBackendError, data: retry401Data)`.
- 401 with `allowsTokenRefresh == false`, no provider, or already retried: throw `.unauthorized(decodedBackendError, data:)`.
- Non-401 failures never call `onRefreshFailed()`.

- [ ] **Step 4: Run request-flow tests and verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter TokenRefreshCoordinatorTests
```

Expected: PASS.

## Phase 3: Upload Failure Mapping

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadTask.swift`
- Add or modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/UploadTaskFailureTests.swift`

- [ ] **Step 1: Write failing upload failure tests**

Create tests using `URLProtocol` stubs and a `URLSessionConfiguration.ephemeral` protocol class. Cover:

```swift
func testUploadFailureWithBackendEnvelopeReturnsBackend()
func testThirdPartyUploadUnauthorizedReturnsHTTPStatusNotUnauthorized()
func testGCSPermanentRedirectWithEmptyBodyRemainsSuccessForDataUpload()
```

For third-party 401:

```swift
guard case NetworkError.httpStatus(let statusCode, let data) = caught else {
    return XCTFail("Expected generic httpStatus, not unauthorized")
}
XCTAssertEqual(statusCode, HTTPStatusCode.unauthorized.rawValue)
```

- [ ] **Step 2: Run upload tests and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter UploadTaskFailureTests
```

Expected: FAIL because upload tasks still throw `.statusCode`.

- [ ] **Step 3: Implement upload parser integration**

Replace upload non-2xx throws with:

```swift
throw NetworkError.fromHTTPFailure(statusCode: httpResponse.statusCode, data: data)
```

Preserve:

```swift
if data.isEmpty && httpResponse.httpStatusCode == .permanentRedirect {
    return data
}
```

Do not introduce token refresh or `.unauthorized` into upload tasks.

- [ ] **Step 4: Run upload tests and verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test --filter UploadTaskFailureTests
```

Expected: PASS.

## Phase 4: Main App Facade and Compatibility Migration

**Files:**
- Modify: `Mavio/Networking/NetworkCore.swift`
- Modify: `Mavio/Networking/NetworkTypeAliases.swift` if needed
- Modify tests only if compile or behavior requires it.

- [ ] **Step 1: Write or update compile-facing assertions**

If existing app tests fail after package migration, update `MavioTests/NetworkWiringTests.swift` only for compile-visible behavior. The expected facade behavior is:

```swift
if case NetworkError.backend(let model, _, _) = error {
    print("Request error:", model)
}
if case NetworkError.unauthorized(let model, _) = error {
    print("Unauthorized request error:", model as Any)
}
```

- [ ] **Step 2: Run app build/test and verify RED if facade is stale**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
```

Expected before migration: FAIL if `.customError`, `.statusCode`, or `.tokenExpired` references remain in app-facing code.

- [ ] **Step 3: Migrate facade**

Update `NetworkCore.send` to log `.backend` and optionally `.unauthorized`. Keep the facade thin; do not add app-level localization or logout behavior here.

- [ ] **Step 4: Run app build/test and verify GREEN**

Run the same `xcodebuild test` command.

Expected: `TEST SUCCEEDED`.

## Phase 5: Global Cleanup, Full Verification, and Review

**Files:**
- All touched files.

- [ ] **Step 1: Search for removed cases and old unsafe shapes**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg "customError|statusCode\\(|tokenExpired|Detail\\(|detail\\?\\.reason|Any\\?" Packages/MavioNetwork/Sources Packages/MavioNetwork/Tests Mavio MavioTests
```

Expected: no production references to removed `NetworkError` cases or old `detail.reason`. Any remaining `Any?` must not be from `NetworkError`.

- [ ] **Step 2: Run full Swift package tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
swift test
```

Expected: all package tests pass.

- [ ] **Step 3: Run full Xcode tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
```

Expected: `TEST SUCCEEDED`.

- [ ] **Step 4: Final spec compliance review**

Check each requirement in `docs/superpowers/specs/2026-06-17-network-error-design.md` against code and tests:
- `BackendError` + `JSONValue` implemented.
- `detail(as:)` exists.
- `.unauthorized` is Mavio API refresh-path only.
- GCS upload 401 maps to `.httpStatus`.
- No `.customError`, `.statusCode(Int, Any?)`, or `.tokenExpired` in the new HTTP failure surface.

- [ ] **Step 5: Final code quality review**

Review for:
- No parser side effects.
- No `JSONSerialization` inside `JSONValue` decoding.
- No request decoder used for backend error envelope.
- No upload refresh behavior added.
- No unrelated refactors.

## Execution Notes

- This workspace is not a git repository, so commit steps are intentionally omitted.
- Follow TDD for each phase: write/update tests first, run and observe RED, implement minimal code, rerun for GREEN.
- Use subagents for implementation/review where practical, but the controller remains responsible for integrating results and final verification.
> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-strict-remediation.md` and `docs/MavioNetworkWiringNotes.md`.
