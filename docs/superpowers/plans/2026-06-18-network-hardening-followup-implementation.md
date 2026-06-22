> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Follow-up Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Finish the follow-up hardening pass for MavioNetwork by removing GCS-specific success coupling, sealing unsafe background upload APIs, tightening request preparation, and adding focused regression coverage.

**Architecture:** Success is modeled as endpoint data through `AcceptableStatusCodes`; the generic pipeline no longer knows GCS 308 semantics. Request construction remains in `PreparedRequest` but gains fail-fast validation and injectable JSON body encoding. Tests are focused on behavior changed in this round.

**Tech Stack:** Swift, Swift Package Manager, XCTest, Xcode iOS simulator tests.

---

## File Structure

- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/AcceptableStatusCodes.swift` for pure status-code success sets.
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/JSONEncoderFactory.swift` for client-wide request JSON encoding.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift` to store `acceptableStatusCodes`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/ResponseDecoder.swift` to remove `isBodyOnlyDecoder` and implement narrow-compatible `.empty`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift` to use `endpoint.acceptableStatusCodes` and remove GCS special cases.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift` to remove `UploadResponsePolicy`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift` to add `invalidRequest(reason:)`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift` to inject `JSONEncoderFactory`.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift` for request validation, encoder factory use, and formatter caching.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift` to seal background session creation.
- Modify `Mavio/Networking/NetworkClient.swift` to seal app-level background session creation.
- Modify `Mavio/Requests/GCSRequests.swift` and any other `gcsResumableChunk` use sites to move GCS success semantics into endpoint data and decoders.
- Modify tests under `Packages/MavioNetwork/Tests/MavioNetworkTests/` and `MavioTests/NetworkWiringTests.swift`.

## Task 1: Empty Response, Acceptable Status Codes, And Decoder Cleanup

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AcceptableStatusCodes.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/ResponseDecoder.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] **Step 1: Write failing tests for AcceptableStatusCodes and default status behavior**

Add tests equivalent to:

```swift
func testAcceptableStatusCodesSuccessContainsOnlySuccessRange() {
    XCTAssertTrue(AcceptableStatusCodes.success.contains(200))
    XCTAssertTrue(AcceptableStatusCodes.success.contains(299))
    XCTAssertFalse(AcceptableStatusCodes.success.contains(300))
    XCTAssertFalse(AcceptableStatusCodes.success.contains(308))
}

func testAcceptableStatusCodesCanAddSingleStatusCode() {
    let codes = AcceptableStatusCodes.success.adding(308)
    XCTAssertTrue(codes.contains(200))
    XCTAssertTrue(codes.contains(308))
    XCTAssertFalse(codes.contains(400))
}

func testAcceptableStatusCodesOnlyAndRange() {
    XCTAssertTrue(AcceptableStatusCodes.only(204).contains(204))
    XCTAssertFalse(AcceptableStatusCodes.only(204).contains(200))
    XCTAssertTrue(AcceptableStatusCodes.range(200...206).contains(206))
    XCTAssertFalse(AcceptableStatusCodes.range(200...206).contains(207))
}

func testStandardEndpointRejectsPermanentRedirectByDefault() async throws {
    let client = makeClient(
        session: StubNetworkSession(dataResponse: response(status: .permanentRedirect, data: Data()))
    )
    let endpoint = Endpoint<Data>(
        destination: .external(URL(string: "https://uploads.example.com/raw")!),
        method: .get,
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected 308 to fail without explicit acceptableStatusCodes")
    } catch NetworkError.httpStatus(let statusCode, let data) {
        XCTAssertEqual(statusCode, HTTPStatusCode.permanentRedirect.rawValue)
        XCTAssertEqual(data, Data())
    } catch {
        XCTFail("Expected httpStatus, got \(error)")
    }
}
```

- [ ] **Step 2: Write failing tests for narrow-compatible empty decoder**

Add tests equivalent to:

```swift
func testResponseDecoderEmptyFactoryAcceptsCompatibleEmptyBodies() throws {
    let decoder = ResponseDecoder<EmptyResponse>.empty
    let response = response(status: .ok, data: Data()).1

    XCTAssertNoThrow(try decoder.decode(response: response, data: Data()))
    XCTAssertNoThrow(try decoder.decode(response: response, data: Data(" \n\t".utf8)))
    XCTAssertNoThrow(try decoder.decode(response: response, data: Data("null".utf8)))
    XCTAssertNoThrow(try decoder.decode(response: response, data: Data("{}".utf8)))
}

func testResponseDecoderEmptyFactoryRejectsNonEmptyBodies() throws {
    let decoder = ResponseDecoder<EmptyResponse>.empty
    let response = response(status: .ok, data: Data()).1

    XCTAssertThrowsError(try decoder.decode(response: response, data: Data("[]".utf8)))
    XCTAssertThrowsError(try decoder.decode(response: response, data: Data(#"{"ok":true}"#.utf8)))
    XCTAssertThrowsError(try decoder.decode(response: response, data: Data("text".utf8)))
}
```

- [ ] **Step 3: Run tests and verify red**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: compile/test failures for missing `AcceptableStatusCodes`, missing `acceptableStatusCodes`, and current strict `.empty`.

- [ ] **Step 4: Implement AcceptableStatusCodes**

Create:

```swift
import Foundation

public struct AcceptableStatusCodes: Sendable, Equatable {
    private let ranges: [ClosedRange<Int>]

    private init(ranges: [ClosedRange<Int>]) {
        self.ranges = ranges
    }

    public static let success = AcceptableStatusCodes(ranges: [200...299])

    public static func only(_ code: Int) -> AcceptableStatusCodes {
        AcceptableStatusCodes(ranges: [code...code])
    }

    public static func range(_ range: ClosedRange<Int>) -> AcceptableStatusCodes {
        AcceptableStatusCodes(ranges: [range])
    }

    public func adding(_ code: Int) -> AcceptableStatusCodes {
        AcceptableStatusCodes(ranges: ranges + [code...code])
    }

    public func contains(_ statusCode: Int) -> Bool {
        ranges.contains { $0.contains(statusCode) }
    }
}
```

- [ ] **Step 5: Add Endpoint.acceptableStatusCodes**

Add `public var acceptableStatusCodes: AcceptableStatusCodes` and initializer parameter `acceptableStatusCodes: AcceptableStatusCodes = .success` before `responseDecoder`, then assign it.

- [ ] **Step 6: Remove ResponseDecoder capability marker**

Change `ResponseDecoder` to:

```swift
public struct ResponseDecoder<Response>: Sendable {
    private let decoder: @Sendable (HTTPURLResponse, Data) throws -> Response

    init(decoder: @escaping @Sendable (HTTPURLResponse, Data) throws -> Response) {
        self.decoder = decoder
    }

    public func decode(response: HTTPURLResponse, data: Data) throws -> Response {
        do {
            return try decoder(response, data)
        } catch let error as NetworkError {
            throw error
        } catch {
            throw NetworkError.decodingFailed(error)
        }
    }

    public static func custom(_ decoder: @escaping @Sendable (HTTPURLResponse, Data) throws -> Response) -> Self {
        Self(decoder: decoder)
    }
}
```

Update `.json`, `.rawData`, and `.empty` factories to use `Self { ... }`.

- [ ] **Step 7: Implement narrow-compatible .empty**

Use this helper logic inside `.empty`:

```swift
Self { _, data in
    guard !data.isEmpty else {
        return EmptyResponse()
    }

    guard let text = String(data: data, encoding: .utf8) else {
        throw NetworkError.invalidResponse
    }

    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return EmptyResponse()
    }

    if trimmed == "null" || trimmed == "{}" {
        return EmptyResponse()
    }

    throw NetworkError.invalidResponse
}
```

- [ ] **Step 8: Change pipeline success gate**

Replace `guard httpResponse.hasSuccessfulStatusCode else` with:

```swift
guard endpoint.acceptableStatusCodes.contains(httpResponse.statusCode) else {
    do {
        return try await handleFailure(...)
    } catch {
        ...
    }
}
```

Remove the `prepared.task.treatsAsSuccessfulUploadResponse` branch, remove `requiresHeaderAwareDecoder` parameter from `decodeAndLogFailure`, and delete the private `NetworkTask` extension containing GCS helpers.

- [ ] **Step 9: Remove UploadResponsePolicy**

Remove `UploadResponsePolicy`, `UploadOptions.responsePolicy`, and `.gcsResumableChunk`. Keep `UploadOptions.standard` and `progressCallbackQueue`.

- [ ] **Step 10: Run focused tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: package pipeline tests pass or only fail in GCS call sites that still reference removed symbols.

## Task 2: Move GCS 308 Semantics Into GCS Endpoints

**Files:**
- Modify: `Mavio/Requests/GCSRequests.swift`
- Modify: `Mavio/Requests/GeminiUploadRequests.swift` only if it references removed GCS policy
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: package tests that referenced `.gcsResumableChunk`

- [ ] **Step 1: Write failing GCS wiring tests**

Update app tests so GCS endpoints assert:

```swift
XCTAssertTrue(endpoint.acceptableStatusCodes.contains(308))
```

and no longer inspect `options.responsePolicy`.

Add decoder tests:

```swift
func testGCSCheckRangeEndpointRejectsPermanentRedirectWithBody() throws {
    let endpoint = try GCSRequests.checkRange(uploadURL: validGCSUploadURL, fileSize: 100)
    let response = HTTPURLResponse(
        url: validGCSUploadURL,
        statusCode: HTTPStatusCode.permanentRedirect.rawValue,
        httpVersion: nil,
        headerFields: ["Range": "bytes=0-40"]
    )!

    XCTAssertThrowsError(
        try decodeCustom(endpoint.responseDecoder, response: response, data: Data("body".utf8))
    ) { error in
        XCTAssertTrue(error is NetworkError)
    }
}
```

Add tests for `200/201 + body` complete and `4xx/5xx` generic pipeline failure if absent.

- [ ] **Step 2: Run tests and verify red**

Run:

```bash
xcodebuild test -project /Users/leoqin/Developer/Mavio/mavio_ios/Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
```

Expected: compile failures from removed `.gcsResumableChunk` or failing assertions until endpoint migration is complete.

- [ ] **Step 3: Migrate GCS endpoints**

For GCS endpoints that previously used:

```swift
task: .uploadData(Data(), options: .gcsResumableChunk)
```

change to:

```swift
task: .uploadData(Data()),
acceptableStatusCodes: .success.adding(308),
```

Move `308` empty-body validation into the custom decoder:

```swift
case .permanentRedirect:
    guard data.isEmpty else {
        throw NetworkError.invalidResponse
    }
    return try parsePersistedRange(from: response, fileSize: fileSize)
```

- [ ] **Step 4: Remove package GCS policy references**

Replace package tests that asserted body-only decoder rejection with acceptable-status behavior. Delete tests that only validated removed `isBodyOnlyDecoder` behavior.

- [ ] **Step 5: Run GCS focused tests**

Run:

```bash
xcodebuild test -project /Users/leoqin/Developer/Mavio/mavio_ios/Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO -only-testing:MavioTests/NetworkWiringTests
```

Expected: NetworkWiringTests pass.

## Task 3: Request Preparation Guard, JSONEncoderFactory, And Client Time Cache

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/JSONEncoderFactory.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [ ] **Step 1: Write failing request validation tests**

Add tests for:

```swift
func testGetWithRequestBodyThrowsInvalidRequest() async throws { ... }
func testDeleteWithRequestBodyThrowsInvalidRequest() async throws { ... }
func testPostPutPatchWithRequestBodyAreAllowed() async throws { ... }
func testGetUploadDataIsNotBlockedBecauseOnlyBodyTaskIsForbidden() async throws { ... }
```

Assertions must pattern-match `NetworkError.invalidRequest(let reason)` and assert the English method name appears in `reason`.

- [ ] **Step 2: Write failing JSON encoder and time tests**

Add tests:

```swift
func testDefaultJSONBodyEncodingMatchesPlainJSONEncoder() async throws { ... }
func testInjectedJSONEncoderFactoryAffectsRequestBody() async throws { ... }
func testClientTimeHeaderRemainsISO8601Parseable() async throws { ... }
func testFormBodyEncodingRemainsUnchanged() async throws { ... }
```

Use a custom factory with `.convertToSnakeCase` and assert `snake_case` output.

- [ ] **Step 3: Run tests and verify red**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter EndpointPreparationTests
```

Expected: missing `invalidRequest`, missing `JSONEncoderFactory`, or failing behavior.

- [ ] **Step 4: Add NetworkError.invalidRequest**

Add:

```swift
case invalidRequest(reason: String)
```

and error description:

```swift
case .invalidRequest(let reason):
    return reason
```

- [ ] **Step 5: Add JSONEncoderFactory**

Create:

```swift
import Foundation

public struct JSONEncoderFactory: Sendable {
    public static let `default` = JSONEncoderFactory { JSONEncoder() }

    public let makeEncoder: @Sendable () -> JSONEncoder

    public init(makeEncoder: @escaping @Sendable () -> JSONEncoder) {
        self.makeEncoder = makeEncoder
    }
}
```

- [ ] **Step 6: Inject JSONEncoderFactory into NetworkClient**

Add `let jsonEncoderFactory: JSONEncoderFactory` and add `jsonEncoderFactory: JSONEncoderFactory = .default` after `logger` in all three initializers, assigning it in each initializer.

- [ ] **Step 7: Validate body task and use injected encoder**

At the top of `prepare`:

```swift
try Self.validateBodyAllowed(method: endpoint.method, task: endpoint.task)
```

Add:

```swift
private static func validateBodyAllowed(method: HTTPMethod, task: NetworkTask) throws {
    guard case .body = task else { return }

    switch method {
    case .get, .delete:
        throw NetworkError.invalidRequest(
            reason: "\(method.rawValue) requests cannot include a request body. Pass parameters with queryItems instead."
        )
    case .post, .put, .patch:
        break
    }
}
```

Change JSON encoding to:

```swift
data: try jsonEncoderFactory.makeEncoder().encode(AnyEncodable(encodable: encodable))
```

- [ ] **Step 8: Cache ISO8601 formatter**

Add after imports:

```swift
private let mavioClientTimeFormatter = ISO8601DateFormatter()
```

Use it in `mavioClientHeaders()`.

- [ ] **Step 9: Run focused tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter EndpointPreparationTests
```

Expected: pass.

## Task 4: Seal Background Upload Session API

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: compile through package and app tests

- [ ] **Step 1: Mark package API unavailable**

Add:

```swift
@available(*, unavailable, message: "Background upload sessions require a complete delegate, relaunch recovery, and task persistence design. This API is intentionally sealed.")
public static func makeBackgroundUploadSession(identifier: String, isDebugMode: Bool = false) -> URLSession
```

Keep body only if Swift requires it for unavailable declaration in this context; otherwise remove implementation.

- [ ] **Step 2: Mark app facade unavailable**

Add:

```swift
@available(*, unavailable, message: "Background upload is not supported until delegate recovery and task persistence are implemented.")
public static func createBackgroundUploadSession(identifier: String) -> URLSession
```

Remove the call to unavailable package API from its body if compilation requires it, or make the body `fatalError("Unavailable")`.

- [ ] **Step 3: Run build/tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests/testDefaultURLSessionDelegateQueueIsNamedSerialQueue
```

Expected: pass.

## Task 5: UploadFile, RefreshTokenIfNeeded, And Focused Regression Tests

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Modify: `MavioTests/NetworkWiringTests.swift` if needed

- [ ] **Step 1: Add uploadFile real-body progress test**

Use `URLSessionNetworkSession` with `UploadEchoURLProtocol` and a real temporary file. Assert progress includes final `1.0`.

- [ ] **Step 2: Add uploadFile missing-file fallback progress test**

Create an endpoint/session path where `UploadBody.file` points to a missing file and progress reporter does not crash when expected bytes are nil. Assert failure is a request failure rather than crash.

- [ ] **Step 3: Add uploadFile 401 external mapping test**

Use a stub upload response with `.unauthorized` and `.uploadFile`; assert external destination maps to `.httpStatus(401, data:)`, not backend/unauthorized.

- [ ] **Step 4: Add refreshTokenIfNeeded tests**

Add package tests:

```swift
func testRefreshTokenIfNeededReturnsCurrentValidTokenWithoutRefresh() async throws { ... }
func testRefreshTokenIfNeededRefreshesNearlyExpiredToken() async throws { ... }
func testRefreshTokenIfNeededWithoutTokenProviderThrowsUnauthorized() async throws { ... }
func testRefreshTokenIfNeededPropagatesRefreshFailureWithoutNotify() async throws { ... }
```

- [ ] **Step 5: Add comment documenting -> Never dependency**

Above `handleRefreshFailure`, add:

```swift
// This helper is intentionally `Never`: callers rely on it to either throw the mapped refresh failure
// or throw cancellation before continuing with a successfully initialized refresh flight.
```

- [ ] **Step 6: Run focused tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter 'NetworkPipelineTests|EndpointAuthPolicyTests'
```

Expected: pass.

## Task 6: Verification And Local Issue Debt

**Files:**
- Create: `docs/superpowers/issues/2026-06-18-network-hardening-followup.md`
- Modify only if verification finds failures.

- [ ] **Step 1: Run package strict concurrency tests**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency
```

Expected: all package tests pass.

- [ ] **Step 2: Run app tests**

Run:

```bash
xcodebuild test -project /Users/leoqin/Developer/Mavio/mavio_ios/Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
```

Expected: `TEST SUCCEEDED`.

- [ ] **Step 3: Run grep verification**

Run:

```bash
rg -n "gcsResumableChunk|isBodyOnlyDecoder|requiresHeaderAware|Thread\\.sleep|progressQueue|makeBackgroundUploadSession\\(" /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork /Users/leoqin/Developer/Mavio/mavio_ios/Mavio /Users/leoqin/Developer/Mavio/mavio_ios/MavioTests
```

Expected: no removed symbols. `makeBackgroundUploadSession` may appear only in unavailable declarations if kept.

- [ ] **Step 4: Record deferred issues locally**

Create a local issue breakdown for:

- refresh state-machine refactor
- URLQueryEncoder/FormURLEncoder test matrix
- RequestBuilder extraction
- true background upload feature

- [ ] **Step 5: Final review**

Dispatch final subagent review for spec compliance and code quality. Address any P0/P1/P2 findings before final response.

---

## Plan Self-Review

- Spec coverage: all confirmed decisions map to Tasks 1-6.
- Placeholder scan: no TBD/TODO placeholders are present.
- Type consistency: `AcceptableStatusCodes`, `JSONEncoderFactory`, `invalidRequest(reason:)`, and `progressCallbackQueue` names match the approved spec.
- Environment note: commit steps are intentionally omitted because `/Users/leoqin/Developer/Mavio/mavio_ios` is not a git repository.
> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-strict-remediation.md` and `docs/MavioNetworkWiringNotes.md`.
