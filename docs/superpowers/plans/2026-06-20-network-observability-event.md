# Network Observability Event Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace string-oriented network logging with a structured, privacy-first observation event that improves transport and decoding diagnostics while preventing URL path/query leakage.

**Architecture:** Introduce `NetworkObservationEvent` and focused observation value types in `NetworkLogging.swift`, then migrate `NetworkClient+EndpointPipeline` and `AppNetworkLogger` to the new API. URL observation stores only metadata, and failure observation stores structured safe diagnostics instead of raw URL/body/header content.

**Tech Stack:** Swift, Foundation, XCTest, OSLog, existing `MavioNetwork` package tests and `MavioTests/NetworkWiringTests`.

---

## Scope

This is a breaking change to `NetworkLogging.log(_:)`. It does not add an external telemetry SDK, metrics backend, tracing propagation, or OSLog signposts.

`to-issues` is not needed for this implementation because the scope is one cohesive subsystem with five dependent vertical slices. Each task is still independently reviewable and testable.

The workspace at `/Users/leoqin/Developer/Mavio/mavio_ios` is not a git repository, so commit steps are intentionally replaced with local verification and a final changed-file summary.

## File Structure

- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkLogging.swift`
  - Own public observation event/value types.
  - Own safe `description` rendering and field sanitization.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
  - Build request/response/failure/cancellation/refresh observations.
  - Stop emitting raw/redacted URL strings.
  - Add transport and decoding failure context at the pipeline boundary.
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
  - Add safe diagnostic helpers or context types only if needed by the pipeline/event model.
  - Preserve existing `NetworkError` cases unless a task explicitly proves a new case is required.
- Modify `Mavio/Networking/AppNetworkLogger.swift`
  - Consume `NetworkObservationEvent`.
  - Log safe structured fields.
- Modify `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Update `CapturingNetworkLogger`.
  - Add/replace tests for URL privacy, transport diagnostics, decoding diagnostics, and event descriptions.
- Modify `MavioTests/NetworkWiringTests.swift`
  - Add/adjust app wiring tests proving `AppNetworkLogger` conforms to the new logging API.

## Task 1: Introduce Structured Observation Event And URL Privacy

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkLogging.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing tests**

In `NetworkPipelineTests.swift`, replace URL expectations in the existing URL logging tests and add a focused event description test. The tests should use the public logger/event interface, not private helpers:

```swift
func testRequestLoggingUsesURLMetadataWithoutRawPathOrQuery() async throws {
    let logger = CapturingNetworkLogger()
    let client = makeClient(
        session: StubNetworkSession(dataResponse: response(status: .ok, data: Data("raw".utf8))),
        authSession: nil,
        logger: logger
    )
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(
            string: "https://uploads.example.com/users/private-user/files/report.pdf?refresh_token=secret-token&email=user@example.com"
        )!),
        method: .get,
        responseDecoder: .rawData
    )

    _ = try await client.send(endpoint)

    let request = try XCTUnwrap(logger.events.first { $0.kind == .request })
    XCTAssertEqual(request.request.url.scheme, "https")
    XCTAssertEqual(request.request.url.host, "uploads.example.com")
    XCTAssertEqual(request.request.url.pathSegmentCount, 4)
    XCTAssertEqual(request.request.url.queryItemCount, 2)

    let logs = logger.messages.joined(separator: " ")
    XCTAssertFalse(logs.contains("private-user"))
    XCTAssertFalse(logs.contains("report.pdf"))
    XCTAssertFalse(logs.contains("refresh_token"))
    XCTAssertFalse(logs.contains("email"))
    XCTAssertFalse(logs.contains("secret-token"))
    XCTAssertFalse(logs.contains("user@example.com"))
}

func testNetworkObservationEventDescriptionSanitizesPublicFieldsAndOmitsRawURL() {
    let event = NetworkObservationEvent(
        kind: .failure,
        requestID: "\treq\nspoof=1 ",
        attempt: 2,
        request: NetworkRequestObservation(
            method: "GET\tPOST",
            url: URLObservation(
                scheme: "https",
                host: "example.test",
                port: nil,
                pathSegmentCount: 3,
                queryItemCount: 2,
                hasFragment: true
            )
        ),
        response: nil,
        failure: NetworkFailureObservation(
            category: "bad\u{0000}category",
            diagnosticSummary: "kind=failure\nsecond\tthird"
        ),
        durationMilliseconds: 12.34,
        message: "kind=failure\nmessage"
    )

    let description = event.description

    XCTAssertFalse(description.contains("\n"))
    XCTAssertFalse(description.contains("\r"))
    XCTAssertFalse(description.contains("\t"))
    XCTAssertFalse(description.contains("\u{0000}"))
    XCTAssertTrue(description.contains("kind=failure"))
    XCTAssertTrue(description.contains("request_id=req_spoof=1"))
    XCTAssertTrue(description.contains("method=GET_POST"))
    XCTAssertTrue(description.contains("scheme=https"))
    XCTAssertTrue(description.contains("host=example.test"))
    XCTAssertTrue(description.contains("path_segments=3"))
    XCTAssertTrue(description.contains("query_count=2"))
    XCTAssertTrue(description.contains("fragment=true"))
    XCTAssertTrue(description.contains("diagnostic=kind=failure_second_third"))
    XCTAssertFalse(description.contains("/users"))
    XCTAssertFalse(description.contains("?"))
}
```

Update `CapturingNetworkLogger` in the same file to compile against the desired API:

```swift
private final class CapturingNetworkLogger: NetworkLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    private var eventStorage: [NetworkObservationEvent] = []

    var messages: [String] {
        lock.withLock { storage }
    }

    var events: [NetworkObservationEvent] {
        lock.withLock { eventStorage }
    }

    func log(_ event: NetworkObservationEvent) {
        lock.withLock {
            eventStorage.append(event)
            storage.append(event.description)
        }
    }
}
```

- [ ] **Step 2: Run tests to verify RED**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testRequestLoggingUsesURLMetadataWithoutRawPathOrQuery|NetworkPipelineTests/testNetworkObservationEventDescriptionSanitizesPublicFieldsAndOmitsRawURL'
```

Expected: build fails because `NetworkObservationEvent`, `NetworkRequestObservation`, `URLObservation`, and `NetworkFailureObservation` do not exist and `NetworkLogging.log(_:)` still expects `NetworkLogEvent`.

- [ ] **Step 3: Implement minimal observation types**

Replace the contents of `NetworkLogging.swift` with the new model, preserving the file header and `NoopNetworkLogger`:

```swift
import Foundation

public struct URLObservation: Sendable, Equatable {
    public let scheme: String
    public let host: String
    public let port: Int?
    public let pathSegmentCount: Int
    public let queryItemCount: Int
    public let hasFragment: Bool

    public init(
        scheme: String,
        host: String,
        port: Int?,
        pathSegmentCount: Int,
        queryItemCount: Int,
        hasFragment: Bool
    ) {
        self.scheme = scheme
        self.host = host
        self.port = port
        self.pathSegmentCount = pathSegmentCount
        self.queryItemCount = queryItemCount
        self.hasFragment = hasFragment
    }
}

public struct NetworkRequestObservation: Sendable, Equatable {
    public let method: String
    public let url: URLObservation

    public init(method: String, url: URLObservation) {
        self.method = method
        self.url = url
    }
}

public struct NetworkResponseObservation: Sendable, Equatable {
    public let statusCode: Int

    public init(statusCode: Int) {
        self.statusCode = statusCode
    }
}

public struct NetworkFailureObservation: Sendable, Equatable {
    public let category: String
    public let diagnosticSummary: String?

    public init(category: String, diagnosticSummary: String? = nil) {
        self.category = category
        self.diagnosticSummary = diagnosticSummary
    }
}

public struct NetworkObservationEvent: Sendable, Equatable, CustomStringConvertible {
    public enum Kind: String, Sendable {
        case request
        case response
        case failure
        case cancellation
        case refreshDiagnostic
    }

    public let kind: Kind
    public let requestID: String
    public let attempt: Int
    public let request: NetworkRequestObservation
    public let response: NetworkResponseObservation?
    public let failure: NetworkFailureObservation?
    public let durationMilliseconds: Double?
    public let message: String?

    public init(
        kind: Kind,
        requestID: String = "",
        attempt: Int = 1,
        request: NetworkRequestObservation,
        response: NetworkResponseObservation? = nil,
        failure: NetworkFailureObservation? = nil,
        durationMilliseconds: Double? = nil,
        message: String? = nil
    ) {
        self.kind = kind
        self.requestID = requestID
        self.attempt = attempt
        self.request = request
        self.response = response
        self.failure = failure
        self.durationMilliseconds = durationMilliseconds
        self.message = message
    }

    public var description: String {
        [
            "kind=\(kind.rawValue)",
            requestID.isEmpty ? nil : "request_id=\(requestID.networkLogDescriptionSanitized)",
            "attempt=\(attempt)",
            request.method.isEmpty ? nil : "method=\(request.method.networkLogDescriptionSanitized)",
            request.url.scheme.isEmpty ? nil : "scheme=\(request.url.scheme.networkLogDescriptionSanitized)",
            request.url.host.isEmpty ? nil : "host=\(request.url.host.networkLogDescriptionSanitized)",
            request.url.port.map { "port=\($0)" },
            "path_segments=\(request.url.pathSegmentCount)",
            "query_count=\(request.url.queryItemCount)",
            "fragment=\(request.url.hasFragment)",
            response.map { "status=\($0.statusCode)" },
            durationMilliseconds.map { "duration_ms=\(String(format: "%.2f", $0))" },
            failure.map { "error=\($0.category.networkLogDescriptionSanitized)" },
            failure?.diagnosticSummary.map { "diagnostic=\($0.networkLogDescriptionSanitized)" },
            message.map { "message=\($0.networkLogDescriptionSanitized)" }
        ]
            .compactMap { $0 }
            .joined(separator: " ")
    }
}

private extension String {
    var networkLogDescriptionSanitized: String {
        var result = String.UnicodeScalarView()
        var pendingSeparator = false

        for scalar in unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar)
                || CharacterSet.controlCharacters.contains(scalar) {
                pendingSeparator = !result.isEmpty
            } else {
                if pendingSeparator {
                    result.append("_")
                    pendingSeparator = false
                }
                result.append(scalar)
            }
        }

        return String(result)
    }
}

public protocol NetworkLogging: Sendable {
    func log(_ event: NetworkObservationEvent)
}

public struct NoopNetworkLogger: NetworkLogging {
    public init() {}

    public func log(_ event: NetworkObservationEvent) {}
}
```

In `NetworkClient+EndpointPipeline.swift`, temporarily keep the old logging call sites compiling by constructing `NetworkObservationEvent` with URL metadata. Add a helper:

```swift
func urlObservation(_ url: URL?) -> URLObservation {
    guard let url,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
        return URLObservation(scheme: "", host: "", port: nil, pathSegmentCount: 0, queryItemCount: 0, hasFragment: false)
    }

    let pathSegments = components.percentEncodedPath
        .split(separator: "/", omittingEmptySubsequences: true)
        .count

    return URLObservation(
        scheme: components.scheme ?? "",
        host: components.host ?? "",
        port: components.port,
        pathSegmentCount: pathSegments,
        queryItemCount: components.queryItems?.count ?? 0,
        hasFragment: components.fragment != nil
    )
}

func requestObservation(_ request: URLRequest) -> NetworkRequestObservation {
    NetworkRequestObservation(
        method: request.httpMethod ?? "",
        url: urlObservation(request.url)
    )
}
```

Then update each `NetworkLogEvent(...)` call to `NetworkObservationEvent(...)` with the equivalent kind, request ID, attempt, `request: requestObservation(request)`, optional response/failure/duration/message.

- [ ] **Step 4: Run tests to verify GREEN**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testRequestLoggingUsesURLMetadataWithoutRawPathOrQuery|NetworkPipelineTests/testNetworkObservationEventDescriptionSanitizesPublicFieldsAndOmitsRawURL'
```

Expected: tests pass.

## Task 2: Migrate Pipeline Request/Response/HTTP Failure Logging

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing tests**

Update existing URL redaction tests to assert no path/query key exposure. Replace `testRequestLoggingRedactsSensitiveURLQueryItems` and `testRequestLoggingRedactsKnownUploadPathSessionTokens` expectations with:

```swift
let logs = logger.messages.joined(separator: " ")
XCTAssertTrue(logs.contains("host=uploads.example.com") || logs.contains("host=generativelanguage.googleapis.com"))
XCTAssertTrue(logs.contains("query_count=2") || logs.contains("query_count=1"))
XCTAssertFalse(logs.contains("upload_id"))
XCTAssertFalse(logs.contains("X-Goog-Signature"))
XCTAssertFalse(logs.contains("safe"))
XCTAssertFalse(logs.contains("session-secret"))
XCTAssertFalse(logs.contains("signature-secret"))
XCTAssertFalse(logs.contains("safe=value"))
XCTAssertFalse(logs.contains("/upload/"))
```

Add a response event shape test:

```swift
func testResponseLoggingUsesStructuredObservationWithoutRawURL() async throws {
    let logger = CapturingNetworkLogger()
    let client = makeClient(
        session: StubNetworkSession(dataResponse: response(status: .ok, data: Data("raw".utf8))),
        authSession: nil,
        logger: logger
    )
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/private/path?token=secret")!),
        method: .get,
        responseDecoder: .rawData
    )

    _ = try await client.send(endpoint)

    let responseEvent = try XCTUnwrap(logger.events.first { $0.kind == .response })
    XCTAssertEqual(responseEvent.response?.statusCode, HTTPStatusCode.ok.rawValue)
    XCTAssertEqual(responseEvent.request.url.host, "uploads.example.com")
    XCTAssertEqual(responseEvent.request.url.queryItemCount, 1)

    let logs = logger.messages.joined(separator: " ")
    XCTAssertFalse(logs.contains("private"))
    XCTAssertFalse(logs.contains("path"))
    XCTAssertFalse(logs.contains("token"))
    XCTAssertFalse(logs.contains("secret"))
}
```

- [ ] **Step 2: Run tests to verify RED**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testRequestLoggingRedactsSensitiveURLQueryItems|NetworkPipelineTests/testRequestLoggingRedactsKnownUploadPathSessionTokens|NetworkPipelineTests/testResponseLoggingUsesStructuredObservationWithoutRawURL|NetworkPipelineTests/testHTTPFailureLogRedactsSensitiveDetails|NetworkPipelineTests/testHTTPFailureLogIncludesSafeDiagnosticSummary'
```

Expected: any remaining old `safe=<redacted>` or raw URL expectations fail until all call sites use `NetworkObservationEvent` and safe URL metadata.

- [ ] **Step 3: Implement pipeline logging migration**

In `NetworkClient+EndpointPipeline.swift`:

- Delete `redactedURLString(_:)` and `redactKnownUploadPathTokens(in:)` after call sites no longer need them.
- Update `logRequest` to:

```swift
func logRequest(_ request: URLRequest, context: NetworkRequestContext, attempt: Int) {
    let headers = request.allHTTPHeaderFields ?? [:]
    let hasSensitiveHeaders = headers.keys.contains { sensitiveHeaderNames.contains($0.lowercased()) }
    logger.log(
        NetworkObservationEvent(
            kind: .request,
            requestID: context.requestID,
            attempt: attempt,
            request: requestObservation(request),
            message: hasSensitiveHeaders ? "sensitive_headers=<redacted>" : nil
        )
    )
}
```

- Update `logResponse` to include `NetworkResponseObservation(statusCode:)`.
- Update `logFailure` and `logCancellation` to include `NetworkFailureObservation(category:diagnosticSummary:)`.
- Update `logRefreshDiagnosticIfNeeded` to use `NetworkObservationEvent` and `NetworkFailureObservation`.

- [ ] **Step 4: Run tests to verify GREEN**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testRequestLoggingRedactsSensitiveURLQueryItems|NetworkPipelineTests/testRequestLoggingRedactsKnownUploadPathSessionTokens|NetworkPipelineTests/testResponseLoggingUsesStructuredObservationWithoutRawURL|NetworkPipelineTests/testHTTPFailureLogRedactsSensitiveDetails|NetworkPipelineTests/testHTTPFailureLogIncludesSafeDiagnosticSummary'
```

Expected: tests pass and no log text contains raw path/query data.

## Task 3: Add Transport Failure Observation Diagnostics

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkLogging.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing test**

Add:

```swift
func testTransportFailureObservationIncludesURLErrorAndNSErrorCodes() async throws {
    let logger = CapturingNetworkLogger()
    let client = makeClient(
        session: ThrowingNetworkSession(error: URLError(.timedOut)),
        authSession: nil,
        logger: logger
    )
    let endpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/private/path?token=secret")!),
        method: .get,
        responseDecoder: .rawData
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected request failure")
    } catch NetworkError.requestFailed {
    } catch {
        XCTFail("Expected requestFailed, got \(error)")
    }

    let failure = try XCTUnwrap(logger.events.first { $0.kind == .failure })
    let diagnostic = try XCTUnwrap(failure.failure?.diagnosticSummary)
    XCTAssertEqual(failure.failure?.category, "request_failed:URLError")
    XCTAssertTrue(diagnostic.contains("category=requestFailed"))
    XCTAssertTrue(diagnostic.contains("underlying=URLError"))
    XCTAssertTrue(diagnostic.contains("urlErrorCode=timedOut"))
    XCTAssertTrue(diagnostic.contains("nsErrorDomain=NSURLErrorDomain"))
    XCTAssertTrue(diagnostic.contains("nsErrorCode=-1001"))

    let logText = logger.messages.joined(separator: " ")
    XCTAssertFalse(logText.contains("private"))
    XCTAssertFalse(logText.contains("path"))
    XCTAssertFalse(logText.contains("token"))
    XCTAssertFalse(logText.contains("secret"))
}
```

- [ ] **Step 2: Run test to verify RED**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testTransportFailureObservationIncludesURLErrorAndNSErrorCodes'
```

Expected: test fails because diagnostic summary only includes `category=requestFailed underlying=URLError`.

- [ ] **Step 3: Implement transport diagnostics**

In `NetworkError.swift`, add private helper methods:

```swift
private static func underlyingDiagnosticSummary(_ error: Error) -> String {
    var fields = ["underlying=\(type(of: error))"]

    if let urlError = error as? URLError {
        fields.append("urlErrorCode=\(urlError.code)")
    }

    let nsError = error as NSError
    fields.append("nsErrorDomain=\(diagnosticToken(nsError.domain))")
    fields.append("nsErrorCode=\(nsError.code)")

    return fields.joined(separator: " ")
}

private static func diagnosticToken(_ value: String) -> String {
    value.unicodeScalars.reduce(into: String.UnicodeScalarView()) { result, scalar in
        if CharacterSet.alphanumerics.contains(scalar) || scalar == "." || scalar == "_" || scalar == "-" {
            result.append(scalar)
        } else if !result.isEmpty {
            result.append("_")
        }
    }.description
}
```

Change `.requestFailed` diagnostic summary to:

```swift
case .requestFailed(let error):
    return "category=requestFailed \(Self.underlyingDiagnosticSummary(error))"
```

Keep existing cancellation behavior unchanged.

- [ ] **Step 4: Run test to verify GREEN**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testTransportFailureObservationIncludesURLErrorAndNSErrorCodes'
```

Expected: test passes.

## Task 4: Add Decoding Failure Observation Context

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing test**

Add:

```swift
func testDecodingFailureObservationIncludesStatusBodyAndCodingPathWithoutBodyText() async throws {
    let logger = CapturingNetworkLogger()
    let body = Data(#"{"value":123,"secret":"body-secret"}"#.utf8)
    let client = makeClient(
        session: StubNetworkSession(dataResponse: response(status: .ok, data: body)),
        authSession: nil,
        logger: logger
    )
    let endpoint = Endpoint<SampleResponse>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/private/json?token=secret")!),
        method: .get,
        responseDecoder: .json()
    )

    do {
        _ = try await client.send(endpoint)
        XCTFail("Expected decoding failure")
    } catch NetworkError.decodingFailed {
    } catch {
        XCTFail("Expected decodingFailed, got \(error)")
    }

    let failure = try XCTUnwrap(logger.events.first { $0.kind == .failure })
    let diagnostic = try XCTUnwrap(failure.failure?.diagnosticSummary)
    XCTAssertEqual(failure.response?.statusCode, HTTPStatusCode.ok.rawValue)
    XCTAssertTrue(diagnostic.contains("category=decodingFailed"))
    XCTAssertTrue(diagnostic.contains("statusCode=200"))
    XCTAssertTrue(diagnostic.contains("retainedBodyBytes=\(body.count)"))
    XCTAssertTrue(diagnostic.contains("originalBodyBytes=\(body.count)"))
    XCTAssertTrue(diagnostic.contains("bodyTruncated=false"))
    XCTAssertTrue(diagnostic.contains("decodingError=typeMismatch"))
    XCTAssertTrue(diagnostic.contains("codingPath=value"))

    let logText = logger.messages.joined(separator: " ")
    XCTAssertFalse(logText.contains("body-secret"))
    XCTAssertFalse(logText.contains(#""secret""#))
    XCTAssertFalse(logText.contains("private"))
    XCTAssertFalse(logText.contains("token"))
}
```

- [ ] **Step 2: Run test to verify RED**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testDecodingFailureObservationIncludesStatusBodyAndCodingPathWithoutBodyText'
```

Expected: test fails because decode failure diagnostics do not include status/body/coding path context.

- [ ] **Step 3: Implement decoding context**

In `NetworkError.swift`, add:

```swift
case decodingFailedWithContext(Error, statusCode: Int, data: RetainedResponseBody)
```

Update `errorDescription`, `diagnosticSummary`, and `isNetworkCancellation` switches to handle the new case. For `diagnosticSummary`:

```swift
case .decodingFailedWithContext(let error, let statusCode, let body):
    return [
        "category=decodingFailed",
        "statusCode=\(statusCode)",
        Self.underlyingDiagnosticSummary(error),
        Self.decodingDiagnosticSummary(error),
        bodyDiagnosticSummary(for: body)
    ].joined(separator: " ")
```

Add:

```swift
private static func decodingDiagnosticSummary(_ error: Error) -> String {
    guard let decodingError = error as? DecodingError else {
        return "decodingError=unknown codingPath=<none>"
    }

    let kind: String
    let context: DecodingError.Context

    switch decodingError {
    case .typeMismatch(_, let errorContext):
        kind = "typeMismatch"
        context = errorContext
    case .valueNotFound(_, let errorContext):
        kind = "valueNotFound"
        context = errorContext
    case .keyNotFound(_, let errorContext):
        kind = "keyNotFound"
        context = errorContext
    case .dataCorrupted(let errorContext):
        kind = "dataCorrupted"
        context = errorContext
    @unknown default:
        return "decodingError=unknown codingPath=<none>"
    }

    let path = context.codingPath.map(\.stringValue).filter { !$0.isEmpty }.joined(separator: ".")
    return [
        "decodingError=\(kind)",
        "codingPath=\(path.isEmpty ? "<none>" : diagnosticToken(path))",
        "debug=\(boundedDiagnosticText(context.debugDescription))"
    ].joined(separator: " ")
}

private static func boundedDiagnosticText(_ value: String) -> String {
    let sanitized = value.unicodeScalars.reduce(into: String.UnicodeScalarView()) { result, scalar in
        if CharacterSet.whitespacesAndNewlines.contains(scalar) || CharacterSet.controlCharacters.contains(scalar) {
            if !result.isEmpty {
                result.append("_")
            }
        } else {
            result.append(scalar)
        }
    }
    let text = String(sanitized)
    guard text.unicodeScalars.count > 160 else {
        return text
    }
    return String(String.UnicodeScalarView(text.unicodeScalars.prefix(160)))
}
```

In `NetworkClient+EndpointPipeline.decodeAndLogFailure`, when catching `NetworkError.decodingFailed(let underlying)`, build:

```swift
let contextualError = NetworkError.decodingFailedWithContext(
    underlying,
    statusCode: response.statusCode,
    data: NetworkError.retainedResponseBody(data)
)
logFailure(contextualError, request: request, response: response, context: context, attempt: attempt, startTime: startTime)
throw contextualError
```

Also update `logFailure` to accept an optional `HTTPURLResponse?` and populate `NetworkResponseObservation` for decode failures. If this changes multiple call sites, provide an overload:

```swift
func logFailure(
    _ error: Error,
    request: URLRequest,
    response: HTTPURLResponse? = nil,
    context: NetworkRequestContext,
    attempt: Int,
    startTime: Date
)
```

- [ ] **Step 4: Run test to verify GREEN**

Run:

```bash
swift test --filter 'NetworkPipelineTests/testDecodingFailureObservationIncludesStatusBodyAndCodingPathWithoutBodyText'
```

Expected: test passes.

## Task 5: Update App Logger And Run Compatibility Checks

**Files:**
- Modify: `Mavio/Networking/AppNetworkLogger.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify tests using `NetworkLogEvent` if any remain.

- [ ] **Step 1: Write the failing app wiring test**

In `NetworkWiringTests.swift`, add:

```swift
func testAppNetworkLoggerConsumesObservationEvents() {
    let logger = AppNetworkLogger(subsystem: "com.mavio.green.tests", category: "network-observation")
    let event = NetworkObservationEvent(
        kind: .request,
        requestID: "req-1",
        attempt: 1,
        request: NetworkRequestObservation(
            method: "GET",
            url: URLObservation(
                scheme: "https",
                host: "api.mavio.test",
                port: nil,
                pathSegmentCount: 2,
                queryItemCount: 1,
                hasFragment: false
            )
        )
    )

    logger.log(event)
}
```

- [ ] **Step 2: Run app test to verify RED if AppNetworkLogger is still old**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerConsumesObservationEvents
```

Expected: build fails until `AppNetworkLogger.log(_:)` accepts `NetworkObservationEvent`.

- [ ] **Step 3: Update AppNetworkLogger**

Replace the body of `log(_:)` in `Mavio/Networking/AppNetworkLogger.swift` with:

```swift
public func log(_ event: NetworkObservationEvent) {
    let requestID = event.requestID
    let method = event.request.method
    let scheme = event.request.url.scheme
    let host = event.request.url.host
    let port = event.request.url.port.map(String.init) ?? ""
    let pathSegments = String(event.request.url.pathSegmentCount)
    let queryCount = String(event.request.url.queryItemCount)
    let hasFragment = String(event.request.url.hasFragment)
    let status = event.response?.statusCode.description ?? ""
    let duration = event.durationMilliseconds.map { String(format: "%.2f", $0) } ?? ""
    let errorCategory = event.failure?.category ?? ""
    let diagnosticSummary = event.failure?.diagnosticSummary ?? ""
    let message = event.message ?? ""

    switch event.kind {
    case .failure:
        logger.error("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
    case .cancellation:
        logger.debug("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
    case .refreshDiagnostic:
        logger.notice("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
    case .request, .response:
        logger.info("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
    }
}
```

- [ ] **Step 4: Search for old API remnants**

Run:

```bash
rg -n "NetworkLogEvent|event\\.url|redactedURLString|safe=<redacted>|/upload/<redacted>" Packages/MavioNetwork/Sources Packages/MavioNetwork/Tests Mavio MavioTests
```

Expected: no production references to `NetworkLogEvent`, `event.url`, or `redactedURLString`; tests should not expect `safe=<redacted>` or `/upload/<redacted>`.

- [ ] **Step 5: Run app wiring test**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerConsumesObservationEvents
```

Expected: `TEST SUCCEEDED`.

## Task 6: Full Verification And Cleanup

**Files:**
- Verify all modified files.

- [ ] **Step 1: Run package tests**

Run:

```bash
swift test
```

from `Packages/MavioNetwork`.

Expected: all package tests pass. One compile-probe test may be skipped when `RUN_COMPILE_PROBES` is unset.

- [ ] **Step 2: Run compile probes**

Run:

```bash
RUN_COMPILE_PROBES=1 swift test
```

from `Packages/MavioNetwork`.

Expected: all package tests pass with no compile-probe skip.

- [ ] **Step 3: Run app network wiring tests**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

Expected: `TEST SUCCEEDED`.

- [ ] **Step 4: Final privacy search**

Run:

```bash
rg -n "safe=<redacted>|/upload/<redacted>|redactedURLString|NetworkLogEvent|event\\.url" Packages/MavioNetwork/Sources Packages/MavioNetwork/Tests Mavio MavioTests
```

Expected: no matches, unless a remaining test explicitly asserts the old symbols are absent.

- [ ] **Step 5: Summarize changed files**

Because the workspace is not a git repository, use:

```bash
find Packages/MavioNetwork/Sources Packages/MavioNetwork/Tests Mavio MavioTests docs/superpowers -type f -newer docs/superpowers/specs/2026-06-20-network-observability-event-design.md
```

Expected: list of files touched during this task. Use the final answer to summarize meaningful source/test changes and verification results.

## Self-Review

- Spec coverage: Event model, URL privacy, transport diagnostics, decoding diagnostics, app logger migration, and full verification are covered.
- Placeholder scan: No TBD/TODO/fill-in steps remain.
- Type consistency: `NetworkObservationEvent`, `NetworkRequestObservation`, `NetworkResponseObservation`, `NetworkFailureObservation`, and `URLObservation` names are consistent across tasks.
- Scope check: This remains one cohesive logging/observability subsystem, so no issue-tracker split is required.
