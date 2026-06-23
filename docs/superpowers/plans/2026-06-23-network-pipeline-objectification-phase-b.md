# Network Pipeline Objectification Phase B Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refactor the MavioNetwork endpoint send path into explicit internal pipeline objects while preserving public API and current networking behavior.

**Architecture:** Keep `NetworkClient.send` as the public entry point and move internal responsibilities into focused collaborators. The pipeline remains the only owner of attempt orchestration, sleep, request replay, cancellation timing, and response body limit ordering.

**Tech Stack:** Swift, Swift Package Manager, XCTest, Xcode build-for-testing, internal package APIs under `Packages/MavioNetwork/Sources/MavioNetwork`.

---

## File Structure

Create these internal source files under `Packages/MavioNetwork/Sources/MavioNetwork/Core`:

- `NetworkEventRecorder.swift`: owns safe construction of `NetworkObservationEvent` values and request context IDs.
- `ResponseDecoderRunner.swift`: owns response decoding and safe decode diagnostic summaries.
- `EndpointReplayRules.swift`: owns current endpoint replay eligibility rules.
- `TransportRetryPolicy.swift`: owns transient transport retry decisions and current backoff calculation.
- `EndpointFailureClassifier.swift`: owns HTTP failure classification and unauthorized body metadata.
- `AuthRetryHandler.swift`: owns proactive refresh, `401` refresh retry decisions, and refresh failure notification rules.
- `EndpointRequestPreparer.swift`: owns endpoint URL construction, managed headers, request body encoding, cache markers, and request-body method validation.
- `EndpointPipeline.swift`: owns one send operation, attempt orchestration, transport calls, body limit ordering, cancellation handling, and collaboration between the extracted objects.
- `NetworkProgressRelay.swift`: owns progress callback lifetime and weak queued delivery.

Keep these existing files:

- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`: reduce to public entry points and thin delegation.
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`: keep stored dependencies unchanged.
- `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`: add source-shape guards and run existing behavior tests.
- `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`: rely on existing focused auth behavior tests.

No public API file should gain a new public type for this phase.

---

### Task 1: Extract Network Event Recording

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkEventRecorder.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing source-shape test**

Add this test near the existing logging tests in `NetworkPipelineTests`.

```swift
func testNetworkEventRecorderOwnsLoggingHelpers() throws {
    let recorderSource = try packageSource(pathComponents: ["Core", "NetworkEventRecorder.swift"])
    let pipelineSource = try packageSource(pathComponents: ["Core", "NetworkClient+EndpointPipeline.swift"])

    XCTAssertTrue(recorderSource.contains("struct NetworkEventRecorder: Sendable"))
    XCTAssertTrue(recorderSource.contains("struct NetworkRequestContext: Sendable"))
    XCTAssertTrue(recorderSource.contains("func logRequest("))
    XCTAssertTrue(recorderSource.contains("func logResponse("))
    XCTAssertTrue(recorderSource.contains("func logFailure("))
    XCTAssertTrue(recorderSource.contains("func logCancellation("))
    XCTAssertTrue(recorderSource.contains("func logRefreshDiagnosticIfNeeded("))
    XCTAssertTrue(recorderSource.contains("private func safeErrorCategory("))
    XCTAssertTrue(recorderSource.contains("private var sensitiveHeaderNames: Set<String>"))
    XCTAssertFalse(recorderSource.contains("func checkCancellationAndLog("))
    XCTAssertTrue(pipelineSource.contains("func checkCancellationAndLog("))

    XCTAssertFalse(pipelineSource.contains("func logRequest("))
    XCTAssertFalse(pipelineSource.contains("func logResponse("))
    XCTAssertFalse(pipelineSource.contains("func logFailure("))
    XCTAssertFalse(pipelineSource.contains("func logCancellation("))
    XCTAssertFalse(pipelineSource.contains("func logRefreshDiagnosticIfNeeded("))
    XCTAssertFalse(pipelineSource.contains("func safeErrorCategory("))
}
```

- [ ] **Step 2: Run the new test and verify it fails**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkEventRecorderOwnsLoggingHelpers
```

Expected: FAIL because `NetworkEventRecorder.swift` does not exist.

- [ ] **Step 3: Create the recorder file**

Create `NetworkEventRecorder.swift` with this type shape. Move the current function bodies for logging, URL observation, safe categories, sensitive header detection, and cancellation logging verbatim from `NetworkClient+EndpointPipeline.swift`.

```swift
//  NetworkEventRecorder.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

struct NetworkRequestContext: Sendable {
    let requestID: String

    init(requestID: String = UUID().uuidString) {
        self.requestID = requestID
    }
}

struct NetworkEventRecorder: Sendable {
    private let logger: any NetworkLogging

    init(logger: any NetworkLogging) {
        self.logger = logger
    }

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

    func logResponse(
        _ response: HTTPURLResponse,
        request: URLRequest,
        context: NetworkRequestContext,
        attempt: Int,
        startTime: Date
    ) {
        logger.log(
            NetworkObservationEvent(
                kind: .response,
                requestID: context.requestID,
                attempt: attempt,
                request: requestObservation(request),
                response: NetworkResponseObservation(statusCode: response.statusCode),
                durationMilliseconds: durationMilliseconds(since: startTime)
            )
        )
    }

    func logFailure(
        _ error: Error,
        request: URLRequest,
        context: NetworkRequestContext,
        attempt: Int,
        startTime: Date,
        response: HTTPURLResponse? = nil,
        diagnosticSummary: String? = nil
    ) {
        logger.log(
            NetworkObservationEvent(
                kind: .failure,
                requestID: context.requestID,
                attempt: attempt,
                request: requestObservation(request),
                response: response.map { NetworkResponseObservation(statusCode: $0.statusCode) },
                failure: NetworkFailureObservation(
                    category: safeErrorCategory(error),
                    diagnosticSummary: diagnosticSummary ?? safeDiagnosticSummary(error)
                ),
                durationMilliseconds: durationMilliseconds(since: startTime),
                message: nil
            )
        )
    }

    func logCancellation(
        _ error: Error,
        request: URLRequest,
        context: NetworkRequestContext,
        attempt: Int,
        startTime: Date
    ) {
        logger.log(
            NetworkObservationEvent(
                kind: .cancellation,
                requestID: context.requestID,
                attempt: attempt,
                request: requestObservation(request),
                failure: NetworkFailureObservation(
                    category: safeErrorCategory(error),
                    diagnosticSummary: safeDiagnosticSummary(error)
                ),
                durationMilliseconds: durationMilliseconds(since: startTime),
                message: nil
            )
        )
    }

    func logRefreshDiagnosticIfNeeded(
        _ error: TokenRefreshFlightError?,
        request: URLRequest,
        context: NetworkRequestContext,
        attempt: Int
    ) {
        guard let error else {
            return
        }

        logger.log(
            NetworkObservationEvent(
                kind: .refreshDiagnostic,
                requestID: context.requestID,
                attempt: attempt,
                request: requestObservation(request),
                failure: NetworkFailureObservation(
                    category: safeErrorCategory(error.underlying),
                    diagnosticSummary: safeDiagnosticSummary(error.underlying)
                ),
                message: "refresh_flight_id=\(error.flightID)"
            )
        )
    }

    private func durationMilliseconds(since startTime: Date) -> Double {
        Date().timeIntervalSince(startTime) * 1000
    }

    private func safeErrorCategory(_ error: Error) -> String {
        if error.isNetworkCancellation {
            return "cancelled"
        }

        guard let networkError = error as? NetworkError else {
            return String(describing: type(of: error))
        }

        switch networkError {
        case .invalidURL:
            return "invalid_url"
        case .invalidRequest:
            return "invalid_request"
        case .requestFailed(let underlying):
            return underlying.isNetworkCancellation
                ? "cancelled"
                : "request_failed:\(safeUnderlyingTypeName(underlying))"
        case .invalidResponse:
            return "invalid_response"
        case .decodingFailed(let underlying):
            return "decoding_failed:\(String(describing: type(of: underlying)))"
        case .unauthorized:
            return "unauthorized"
        case .backend(_, let statusCode, _):
            return "backend_status:\(statusCode)"
        case .httpStatus(let statusCode, _):
            return "http_status:\(statusCode)"
        case .responseTooLarge:
            return "response_too_large"
        case .fileNotFound:
            return "file_not_found"
        case .unknown:
            return "unknown"
        }
    }

    private func safeDiagnosticSummary(_ error: Error) -> String? {
        (error as? NetworkError)?.diagnosticSummary
    }

    private func safeUnderlyingTypeName(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return "URLError"
        }

        return String(describing: type(of: error))
    }

    private var sensitiveHeaderNames: Set<String> {
        [
            "authorization",
            "proxy-authorization",
            "cookie",
            "set-cookie",
            "x-api-key",
            "api-key",
            "x-goog-api-key"
        ]
    }

    private func urlObservation(_ url: URL?) -> URLObservation {
        guard let url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return URLObservation(scheme: "", host: "", port: nil, pathSegmentCount: 0, queryItemCount: 0, hasFragment: false)
        }

        let pathSegmentCount = components.path
            .split(separator: "/")
            .count

        return URLObservation(
            scheme: components.scheme ?? "",
            host: components.host ?? "",
            port: components.port,
            pathSegmentCount: pathSegmentCount,
            queryItemCount: components.queryItems?.count ?? 0,
            hasFragment: components.fragment != nil
        )
    }

    private func requestObservation(_ request: URLRequest) -> NetworkRequestObservation {
        NetworkRequestObservation(
            method: request.httpMethod ?? "",
            url: urlObservation(request.url)
        )
    }
}
```

- [ ] **Step 4: Replace call sites**

Inside `NetworkClient+EndpointPipeline.swift`, replace calls to removed helper methods with `eventRecorder` calls.

Add this computed helper in the private extension while the pipeline still lives on `NetworkClient`:

```swift
var eventRecorder: NetworkEventRecorder {
    NetworkEventRecorder(logger: logger)
}
```

Then make these mechanical replacements:

```swift
logRefreshDiagnosticIfNeeded(proactiveRefresh.failure, request: prepared.urlRequest, context: context, attempt: attempt)
logRequest(prepared.urlRequest, context: context, attempt: attempt)
```

becomes:

```swift
eventRecorder.logRefreshDiagnosticIfNeeded(proactiveRefresh.failure, request: prepared.urlRequest, context: context, attempt: attempt)
eventRecorder.logRequest(prepared.urlRequest, context: context, attempt: attempt)
```

Apply the same `eventRecorder.` prefix replacement for `logResponse`, `logFailure`, and `logCancellation`.

Keep `checkCancellationAndLog` in `NetworkClient+EndpointPipeline.swift` while the pipeline still lives there. This helper owns cancellation timing: it should run `Task.checkCancellation()` and call `eventRecorder.logCancellation(...)` in the catch path before rethrowing.

Remove these functions from `NetworkClient+EndpointPipeline.swift` after all call sites compile:

```swift
logRequest
logResponse
logFailure
logCancellation
logRefreshDiagnosticIfNeeded
durationMilliseconds
safeErrorCategory
safeDiagnosticSummary
safeUnderlyingTypeName
sensitiveHeaderNames
urlObservation
requestObservation
```

Move `NetworkRequestContext` out of `NetworkClient+EndpointPipeline.swift`; the new definition in `NetworkEventRecorder.swift` replaces it.

- [ ] **Step 5: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkEventRecorderOwnsLoggingHelpers
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testHTTPFailureLogRedactsSensitiveDetails
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testTransportFailureObservationIncludesURLErrorAndNSErrorCodes
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testDecodingFailureObservationIncludesStatusBodyAndCodingPathWithoutBodyText
```

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/NetworkEventRecorder.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: extract network event recorder"
git add Packages/MavioNetwork
git commit -m "chore: integrate network event recorder extraction"
```

---

### Task 2: Extract Response Decoder Runner

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/ResponseDecoderRunner.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write the failing source-shape test**

Add this test near `testDecodingFailureObservationIncludesStatusBodyAndCodingPathWithoutBodyText`.

```swift
func testResponseDecoderRunnerOwnsDecodeDiagnostics() throws {
    let runnerSource = try packageSource(pathComponents: ["Core", "ResponseDecoderRunner.swift"])
    let pipelineSource = try packageSource(pathComponents: ["Core", "NetworkClient+EndpointPipeline.swift"])

    XCTAssertTrue(runnerSource.contains("struct ResponseDecoderRunner: Sendable"))
    XCTAssertTrue(runnerSource.contains("func decode<Response: Sendable>("))
    XCTAssertTrue(runnerSource.contains("func diagnosticSummary("))
    XCTAssertTrue(runnerSource.contains("func bodyDiagnosticSummary("))
    XCTAssertTrue(runnerSource.contains("func decodingErrorDiagnosticSummary("))
    XCTAssertTrue(runnerSource.contains("func diagnosticToken("))

    XCTAssertFalse(pipelineSource.contains("func decodingDiagnosticSummary("))
    XCTAssertFalse(pipelineSource.contains("func bodyDiagnosticSummary("))
    XCTAssertFalse(pipelineSource.contains("func decodingErrorDiagnosticSummary("))
    XCTAssertFalse(pipelineSource.contains("func diagnosticToken("))
}
```

- [ ] **Step 2: Run the new test and verify it fails**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testResponseDecoderRunnerOwnsDecodeDiagnostics
```

Expected: FAIL because `ResponseDecoderRunner.swift` does not exist.

- [ ] **Step 3: Create the decoder runner**

Create `ResponseDecoderRunner.swift`. Move the current diagnostic helper bodies from `NetworkClient+EndpointPipeline.swift` into this file.

```swift
//  ResponseDecoderRunner.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

struct ResponseDecoderRunner: Sendable {
    func decode<Response: Sendable>(
        _ responseDecoder: ResponseDecoder<Response>,
        response: HTTPURLResponse,
        data: Data
    ) throws -> Response {
        try responseDecoder.decode(response: response, data: data)
    }

    func diagnosticSummary(
        for error: Error,
        response: HTTPURLResponse,
        data: Data
    ) -> String? {
        guard case .decodingFailed(let underlying) = error as? NetworkError else {
            return (error as? NetworkError)?.diagnosticSummary
        }

        let retainedBody = NetworkError.retainedResponseBody(data)
        return [
            "category=decodingFailed",
            "underlying=\(type(of: underlying))",
            "statusCode=\(response.statusCode)",
            bodyDiagnosticSummary(for: retainedBody),
            decodingErrorDiagnosticSummary(for: underlying)
        ]
            .compactMap { $0 }
            .joined(separator: " ")
    }

    func bodyDiagnosticSummary(for body: RetainedResponseBody) -> String {
        [
            "retainedBodyBytes=\(body.data.count)",
            "originalBodyBytes=\(body.originalByteCount)",
            "bodyTruncated=\(body.isTruncated)"
        ].joined(separator: " ")
    }

    func decodingErrorDiagnosticSummary(for error: Error) -> String? {
        guard let decodingError = error as? DecodingError else {
            return nil
        }

        switch decodingError {
        case .typeMismatch(_, let context):
            return decodingErrorDiagnosticSummary(kind: "typeMismatch", context: context)
        case .valueNotFound(_, let context):
            return decodingErrorDiagnosticSummary(kind: "valueNotFound", context: context)
        case .keyNotFound(let key, let context):
            let contextPath = context.codingPath + [key]
            return decodingErrorDiagnosticSummary(kind: "keyNotFound", codingPath: contextPath, debugDescription: context.debugDescription)
        case .dataCorrupted(let context):
            return decodingErrorDiagnosticSummary(kind: "dataCorrupted", context: context)
        @unknown default:
            return "decodingError=unknown"
        }
    }

    func decodingErrorDiagnosticSummary(kind: String, context: DecodingError.Context) -> String {
        decodingErrorDiagnosticSummary(
            kind: kind,
            codingPath: context.codingPath,
            debugDescription: context.debugDescription
        )
    }

    func decodingErrorDiagnosticSummary(
        kind: String,
        codingPath: [any CodingKey],
        debugDescription: String
    ) -> String {
        [
            "decodingError=\(kind)",
            "codingPath=\(diagnosticToken(codingPath.map(\.stringValue).joined(separator: "."), empty: "<root>"))",
            "debug=\(diagnosticToken(debugDescription, empty: "empty"))"
        ].joined(separator: " ")
    }

    func diagnosticToken(_ value: String, empty: String) -> String {
        var result = String.UnicodeScalarView()
        var pendingSeparator = false
        let allowedPunctuation = CharacterSet(charactersIn: "._-<>")

        for scalar in value.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) || allowedPunctuation.contains(scalar) {
                if pendingSeparator, !result.isEmpty {
                    result.append("_")
                }
                result.append(scalar)
                pendingSeparator = false
            } else {
                pendingSeparator = !result.isEmpty
            }
        }

        let token = String(result)
        return token.isEmpty ? empty : token
    }
}
```

- [ ] **Step 4: Replace decode helper in the pipeline**

Change `decodeAndLogFailure` in `NetworkClient+EndpointPipeline.swift` so it creates a runner and recorder.

Use this shape:

```swift
func decodeAndLogFailure<Response: Sendable>(
    _ responseDecoder: ResponseDecoder<Response>,
    response: HTTPURLResponse,
    data: Data,
    request: URLRequest,
    context: NetworkRequestContext,
    attempt: Int,
    startTime: Date
) throws -> Response {
    let decoderRunner = ResponseDecoderRunner()
    let decoded: Response
    do {
        decoded = try decoderRunner.decode(responseDecoder, response: response, data: data)
    } catch {
        if error.isNetworkCancellation {
            eventRecorder.logCancellation(error, request: request, context: context, attempt: attempt, startTime: startTime)
            throw CancellationError()
        }

        eventRecorder.logFailure(
            error,
            request: request,
            context: context,
            attempt: attempt,
            startTime: startTime,
            response: response,
            diagnosticSummary: decoderRunner.diagnosticSummary(for: error, response: response, data: data)
        )
        throw error
    }

    try checkCancellationAndLog(request: request, context: context, attempt: attempt, startTime: startTime)
    return decoded
}
```

Remove the moved diagnostic helper functions from `NetworkClient+EndpointPipeline.swift`. Keep the pipeline-owned cancellation helper; it should continue to call `eventRecorder.logCancellation(...)`.

- [ ] **Step 5: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testResponseDecoderRunnerOwnsDecodeDiagnostics
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testDecodingFailureObservationIncludesStatusBodyAndCodingPathWithoutBodyText
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testResponseDecoderCustomFactoryPreservesCancellation
```

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/ResponseDecoderRunner.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: extract response decoder runner"
git add Packages/MavioNetwork
git commit -m "chore: integrate response decoder runner extraction"
```

---

### Task 3: Extract Replay Rules and Transport Retry Policy

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointReplayRules.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing policy tests**

Add these tests near the existing transport retry tests.

```swift
func testEndpointReplayRulesKeepCurrentAutomaticGetPlainBehavior() throws {
    let getPlain = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .get,
        responseDecoder: .rawData
    )
    let postBody = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .post,
        task: .body(.data(Data("payload".utf8))),
        responseDecoder: .rawData
    )
    let replaySafePost = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .post,
        task: .body(.data(Data("payload".utf8))),
        replayPolicy: .replaySafe,
        responseDecoder: .rawData
    )
    let neverGet = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .get,
        replayPolicy: .never,
        responseDecoder: .rawData
    )

    XCTAssertTrue(EndpointReplayRules.allowsReplay(getPlain))
    XCTAssertFalse(EndpointReplayRules.allowsReplay(postBody))
    XCTAssertTrue(EndpointReplayRules.allowsReplay(replaySafePost))
    XCTAssertFalse(EndpointReplayRules.allowsReplay(neverGet))
}

func testTransportRetryPolicyKeepsCurrentTransientReplaySafeBehavior() throws {
    let policy = TransportRetryPolicy()
    let replayable = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .get,
        responseDecoder: .rawData
    )
    let nonReplayable = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .post,
        task: .body(.data(Data("payload".utf8))),
        responseDecoder: .rawData
    )

    if case .retry = policy.decision(for: .requestFailed(URLError(.timedOut)), endpoint: replayable, attempt: 1) {
    } else {
        XCTFail("Expected replayable timeout to retry")
    }

    if case .doNotRetry = policy.decision(for: .requestFailed(URLError(.timedOut)), endpoint: nonReplayable, attempt: 1) {
    } else {
        XCTFail("Expected non-replayable timeout not to retry")
    }

    if case .doNotRetry = policy.decision(for: .requestFailed(URLError(.badServerResponse)), endpoint: replayable, attempt: 1) {
    } else {
        XCTFail("Expected non-transient URL error not to retry")
    }

    if case .doNotRetry = policy.decision(for: .requestFailed(URLError(.timedOut)), endpoint: replayable, attempt: 3) {
    } else {
        XCTFail("Expected attempt 3 not to schedule another retry")
    }
}
```

- [ ] **Step 2: Run the new tests and verify they fail**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testEndpointReplayRulesKeepCurrentAutomaticGetPlainBehavior
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testTransportRetryPolicyKeepsCurrentTransientReplaySafeBehavior
```

Expected: FAIL because the new internal types do not exist.

- [ ] **Step 3: Create endpoint replay rules**

Create `EndpointReplayRules.swift`:

```swift
//  EndpointReplayRules.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

enum EndpointReplayRules {
    static func allowsReplay<Response: Sendable>(_ endpoint: Endpoint<Response>) -> Bool {
        switch endpoint.replayPolicy {
        case .replaySafe:
            return true
        case .never:
            return false
        case .automatic:
            guard endpoint.method == .get else {
                return false
            }

            if case .plain = endpoint.task {
                return true
            }

            return false
        }
    }
}
```

- [ ] **Step 4: Create transport retry policy**

Create `TransportRetryPolicy.swift`:

```swift
//  TransportRetryPolicy.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

enum TransportRetryDecision: Sendable {
    case retry(after: Duration)
    case doNotRetry
}

struct TransportRetryPolicy: Sendable {
    func decision<Response: Sendable>(
        for error: NetworkError,
        endpoint: Endpoint<Response>,
        attempt: Int
    ) -> TransportRetryDecision {
        guard attempt < 3,
              EndpointReplayRules.allowsReplay(endpoint),
              let underlying = requestFailureUnderlyingError(error),
              isTransientTransportFailure(underlying) else {
            return .doNotRetry
        }

        return .retry(after: retryDelay(beforeAttemptAfter: attempt))
    }

    func requestFailureUnderlyingError(_ error: NetworkError) -> Error? {
        guard case .requestFailed(let underlying) = error else {
            return nil
        }

        return underlying
    }

    func isTransientTransportFailure(_ error: Error) -> Bool {
        let urlErrorCode: URLError.Code?
        if let urlError = error as? URLError {
            urlErrorCode = urlError.code
        } else {
            let nsError = error as NSError
            urlErrorCode = nsError.domain == NSURLErrorDomain ? URLError.Code(rawValue: nsError.code) : nil
        }

        switch urlErrorCode {
        case .timedOut,
             .cannotFindHost,
             .cannotConnectToHost,
             .dnsLookupFailed,
             .networkConnectionLost,
             .notConnectedToInternet:
            return true
        default:
            return false
        }
    }

    func retryDelay(beforeAttemptAfter attempt: Int) -> Duration {
        let baseNanoseconds = 200_000_000
        let cappedAttempt = max(1, min(attempt, 10))
        let exponentialNanoseconds = baseNanoseconds << (cappedAttempt - 1)
        let jitterNanoseconds = Int.random(in: 0...(exponentialNanoseconds / 2))

        return .nanoseconds(exponentialNanoseconds + jitterNanoseconds)
    }
}
```

- [ ] **Step 5: Replace transport retry call sites**

In `NetworkClient+EndpointPipeline.swift`, replace this pattern:

```swift
if shouldRetryTransportFailure(error, for: endpoint, attempt: attempt) {
    try await sleepBeforeTransportRetry(attempt: attempt)
    return try await execute(
        endpoint,
        progressRelay: progressRelay,
        hasRetriedAfterRefresh: hasRetriedAfterRefresh,
        authorizationTokenOverride: authorizationTokenOverride,
        context: context,
        attempt: attempt + 1
    )
}
```

with this pattern:

```swift
switch TransportRetryPolicy().decision(for: error, endpoint: endpoint, attempt: attempt) {
case .retry(let delay):
    try await sleepBeforeTransportRetry(delay: delay)
    return try await execute(
        endpoint,
        progressRelay: progressRelay,
        hasRetriedAfterRefresh: hasRetriedAfterRefresh,
        authorizationTokenOverride: authorizationTokenOverride,
        context: context,
        attempt: attempt + 1
    )
case .doNotRetry:
    break
}
```

Change `sleepBeforeTransportRetry` to accept the policy-provided duration:

```swift
func sleepBeforeTransportRetry(delay: Duration) async throws {
    try Task.checkCancellation()
    try await retrySleeper(delay)
    try Task.checkCancellation()
}
```

Replace all uses of `allowsReplayAfterRefresh(endpoint)` with `EndpointReplayRules.allowsReplay(endpoint)`.

Remove these functions from `NetworkClient+EndpointPipeline.swift` after all call sites compile:

```swift
allowsReplayAfterRefresh
shouldRetryTransportFailure
requestFailureUnderlyingError
isTransientTransportFailure
retryDelay
```

- [ ] **Step 6: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testEndpointReplayRulesKeepCurrentAutomaticGetPlainBehavior
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testTransportRetryPolicyKeepsCurrentTransientReplaySafeBehavior
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testReplaySafeGetRetriesTransientTimeoutAndUsesInjectedSleeper
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testPostBodyDoesNotRetryTransientTimeoutWithoutReplaySafeOptIn
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testCancellationDoesNotRetryTransientFailure
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testHTTP500429And503DoNotRetryByDefault
```

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointReplayRules.swift Sources/MavioNetwork/Core/TransportRetryPolicy.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: extract transport retry policy"
git add Packages/MavioNetwork
git commit -m "chore: integrate transport retry policy extraction"
```

---

### Task 4: Extract Endpoint Failure Classifier

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointFailureClassifier.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing classifier tests**

Add these tests near the HTTP failure tests.

```swift
func testEndpointFailureClassifierMapsRefreshableUnauthorizedAndTerminalFailures() throws {
    let classifier = EndpointFailureClassifier()
    let unauthorizedBody = CollectedHTTPBody(
        retainedData: Data(#"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.utf8),
        observedByteCount: Data(#"{"code":"Unauthorized","detail":null,"msg":"expired"}"#.utf8).count
    )
    let refreshableEndpoint = Endpoint<Data>(
        destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
        method: .get,
        responseDecoder: .rawData
    )

    switch classifier.classifyFailure(for: refreshableEndpoint, statusCode: HTTPStatusCode.unauthorized.rawValue, body: unauthorizedBody) {
    case .refreshableUnauthorized(let body):
        XCTAssertEqual(body.originalByteCount, unauthorizedBody.observedByteCount)
    case .terminal:
        XCTFail("Expected refreshable unauthorized")
    }

    let externalEndpoint = Endpoint<Data>(
        destination: try externalDestination(URL(string: "https://uploads.example.com/raw")!),
        method: .get,
        responseDecoder: .rawData
    )
    let externalBody = CollectedHTTPBody(retainedData: Data("forbidden".utf8), observedByteCount: 9)

    switch classifier.classifyFailure(for: externalEndpoint, statusCode: HTTPStatusCode.forbidden.rawValue, body: externalBody) {
    case .refreshableUnauthorized:
        XCTFail("Expected terminal external failure")
    case .terminal(let error):
        guard case .httpStatus(let statusCode, let retainedBody) = error else {
            XCTFail("Expected httpStatus, got \(error)")
            return
        }
        XCTAssertEqual(statusCode, HTTPStatusCode.forbidden.rawValue)
        XCTAssertEqual(retainedBody.originalByteCount, externalBody.observedByteCount)
    }
}
```

- [ ] **Step 2: Run the new test and verify it fails**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testEndpointFailureClassifierMapsRefreshableUnauthorizedAndTerminalFailures
```

Expected: FAIL because `EndpointFailureClassifier` does not exist.

- [ ] **Step 3: Create the classifier**

Create `EndpointFailureClassifier.swift` by moving `UnauthorizedFailureBody`, `EndpointFailureClassification`, `failure`, `classifyFailure`, and unauthorized error helpers out of `NetworkClient+EndpointPipeline.swift`.

```swift
//  EndpointFailureClassifier.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

struct EndpointFailureClassifier: Sendable {
    func classifyFailure<Response: Sendable>(
        for endpoint: Endpoint<Response>,
        statusCode: Int,
        body: CollectedHTTPBody
    ) -> EndpointFailureClassification {
        if case .mavio(_, .refreshable) = endpoint.destination,
           HTTPStatusCode(rawValue: statusCode) == .unauthorized,
           EndpointReplayRules.allowsReplay(endpoint) {
            return .refreshableUnauthorized(UnauthorizedFailureBody(body: body))
        }

        return .terminal(failure(
            for: endpoint.destination,
            statusCode: statusCode,
            body: body
        ))
    }

    func failure(
        for destination: NetworkDestination,
        statusCode: Int,
        body: CollectedHTTPBody
    ) -> NetworkError {
        switch destination {
        case .mavio:
            if HTTPStatusCode(rawValue: statusCode) == .unauthorized {
                return unauthorizedError(from: body)
            }
            return NetworkError.fromHTTPFailure(statusCode: statusCode, body: body)
        case .external:
            return .httpStatus(statusCode: statusCode, data: body.retainedResponseBody)
        }
    }

    func unauthorizedError(from data: Data) -> NetworkError {
        unauthorizedError(from: UnauthorizedFailureBody(data: data))
    }

    func unauthorizedError(from body: CollectedHTTPBody) -> NetworkError {
        unauthorizedError(from: UnauthorizedFailureBody(body: body))
    }

    func unauthorizedError(from body: UnauthorizedFailureBody) -> NetworkError {
        .unauthorized(
            body.backend,
            data: body.retainedBody
        )
    }
}

enum EndpointFailureClassification: Sendable {
    case refreshableUnauthorized(UnauthorizedFailureBody)
    case terminal(NetworkError)
}

struct UnauthorizedFailureBody: Sendable {
    let retainedBody: RetainedResponseBody
    let backend: BackendError?

    init(data: Data) {
        self.retainedBody = NetworkError.retainedResponseBody(data)
        self.backend = NetworkError.decodeBackendError(from: data)
    }

    init(body: CollectedHTTPBody) {
        self.retainedBody = body.retainedResponseBody
        self.backend = NetworkError.decodeBackendError(from: body.retainedData)
    }

    var originalByteCount: Int {
        retainedBody.originalByteCount
    }
}
```

- [ ] **Step 4: Replace classifier call sites**

In `NetworkClient+EndpointPipeline.swift`, replace:

```swift
switch classifyFailure(
    for: endpoint,
    statusCode: httpResponse.statusCode,
    body: responseBody
) {
```

with:

```swift
switch EndpointFailureClassifier().classifyFailure(
    for: endpoint,
    statusCode: httpResponse.statusCode,
    body: responseBody
) {
```

Replace these unauthorized error calls:

```swift
unauthorizedError(from: data)
unauthorizedError(from: body)
unauthorizedError(from: unauthorizedBody)
```

with these explicit classifier calls:

```swift
EndpointFailureClassifier().unauthorizedError(from: data)
EndpointFailureClassifier().unauthorizedError(from: body)
EndpointFailureClassifier().unauthorizedError(from: unauthorizedBody)
```

Remove the moved types and functions from `NetworkClient+EndpointPipeline.swift`.

- [ ] **Step 5: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testEndpointFailureClassifierMapsRefreshableUnauthorizedAndTerminalFailures
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testHTTPFailureLogIncludesSafeDiagnosticSummary
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpoint401BodyLimitDoesNotBlockRefreshRetry
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpointUnauthorizedWithoutAuthSessionBodyLimitThrowsResponseTooLarge
```

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointFailureClassifier.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: extract endpoint failure classifier"
git add Packages/MavioNetwork
git commit -m "chore: integrate endpoint failure classifier extraction"
```

---

### Task 5: Extract Auth Retry Handler

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing source-shape test**

Add this test near the transport and logging source-shape tests in `NetworkPipelineTests`.

```swift
func testAuthRetryHandlerDoesNotReplayRequestsDirectly() throws {
    let handlerSource = try packageSource(pathComponents: ["Core", "AuthRetryHandler.swift"])
    let pipelineSource = try packageSource(pathComponents: ["Core", "NetworkClient+EndpointPipeline.swift"])

    XCTAssertTrue(handlerSource.contains("struct AuthRetryHandler: Sendable"))
    XCTAssertTrue(handlerSource.contains("enum ProactiveRefreshResult"))
    XCTAssertTrue(handlerSource.contains("enum AuthRetryDecision"))
    XCTAssertTrue(handlerSource.contains("func refreshTokenBestEffortIfNeeded("))
    XCTAssertTrue(handlerSource.contains("func retryDecisionAfterUnauthorized("))
    XCTAssertTrue(handlerSource.contains("func shouldNotifyRefreshFailure("))

    XCTAssertFalse(handlerSource.contains("func execute<Response: Sendable>"))
    XCTAssertFalse(handlerSource.contains("perform("))
    XCTAssertFalse(handlerSource.contains("networkSession"))
    XCTAssertFalse(pipelineSource.contains("func refreshTokenBestEffortIfNeeded("))
    XCTAssertFalse(pipelineSource.contains("func refreshAndRetryIfPossible("))
    XCTAssertFalse(pipelineSource.contains("func handleRefreshFailure("))
    XCTAssertFalse(pipelineSource.contains("func shouldNotifyRefreshFailure("))
}
```

- [ ] **Step 2: Run the new test and verify it fails**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testAuthRetryHandlerDoesNotReplayRequestsDirectly
```

Expected: FAIL because `AuthRetryHandler.swift` does not exist.

- [ ] **Step 3: Create auth retry handler**

Create `AuthRetryHandler.swift`. Move proactive refresh and refresh failure notification logic out of `NetworkClient+EndpointPipeline.swift`.

```swift
//  AuthRetryHandler.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

struct AuthRetryHandler: Sendable {
    let authSession: (any AuthSessionRefreshing)?

    init(authSession: (any AuthSessionRefreshing)?) {
        self.authSession = authSession
    }

    func refreshTokenBestEffortIfNeeded(
        for destination: NetworkDestination,
        hasRetriedAfterRefresh: Bool
    ) async throws -> ProactiveRefreshResult {
        guard let authSession else {
            return .none
        }

        guard case .mavio(_, let auth) = destination,
              auth != .none else {
            return .none
        }

        guard auth == .refreshable, !hasRetriedAfterRefresh else {
            let token = try await authSession.accessToken(policy: .reuseIfValid)
            try Task.checkCancellation()
            return .token(token.accessToken)
        }

        do {
            let token = try await authSession.accessToken(policy: .reuseIfValid)
            try Task.checkCancellation()
            return .token(token.accessToken)
        } catch let error as TokenRefreshFlightError {
            if error.underlying.isNetworkCancellation {
                throw CancellationError()
            }

            if error.stage == .commit {
                throw error.underlying
            }

            if error.underlying is NetworkError,
               shouldNotifyRefreshFailure(for: error) {
                try await reportRefreshFailureIfNeeded(error)
                throw error.underlying
            }

            return .failed(error)
        } catch let error as AuthSessionReuseRefreshFailure {
            if error.refreshError.underlying.isNetworkCancellation {
                throw CancellationError()
            }

            if error.refreshError.stage == .commit {
                throw error.refreshError.underlying
            }

            if error.refreshError.underlying is NetworkError,
               shouldNotifyRefreshFailure(for: error.refreshError) {
                try await reportRefreshFailureIfNeeded(error.refreshError)
                throw error.refreshError.underlying
            }

            return .failed(error.refreshError, fallbackToken: error.currentAccessToken)
        } catch {
            if error.isNetworkCancellation {
                throw CancellationError()
            }

            return .none
        }
    }

    func retryDecisionAfterUnauthorized(
        unauthorizedBody: UnauthorizedFailureBody,
        hasRetriedAfterRefresh: Bool,
        proactiveRefreshFailure: TokenRefreshFlightError?
    ) async throws -> AuthRetryDecision {
        try Task.checkCancellation()

        if let proactiveRefreshFailure {
            try await handleRefreshFailure(proactiveRefreshFailure)
            return .terminalUnauthorized
        }

        guard !hasRetriedAfterRefresh, let authSession else {
            if hasRetriedAfterRefresh, let authSession {
                await authSession.handleRefreshFailure()
            }
            return .terminalUnauthorized
        }

        do {
            let token = try await authSession.accessToken(policy: .forceRefresh)
            return .retry(authorizationToken: token.accessToken)
        } catch let error as TokenRefreshFlightError {
            try await handleRefreshFailure(error)
            return .terminalUnauthorized
        }
    }

    func handleRefreshFailure(_ error: TokenRefreshFlightError) async throws {
        if error.underlying.isNetworkCancellation {
            throw CancellationError()
        }

        guard shouldNotifyRefreshFailure(for: error) else {
            throw error.underlying
        }

        try await reportRefreshFailureIfNeeded(error)
    }

    func shouldNotifyRefreshFailure(for error: TokenRefreshFlightError) -> Bool {
        switch error.stage {
        case .refresh:
            return shouldNotifyRefreshFailure(for: error.underlying)
        case .commit:
            return shouldNotifyCommitFailureAsRefreshFailure(for: error.underlying)
        }
    }

    func shouldNotifyCommitFailureAsRefreshFailure(for error: Error) -> Bool {
        guard let networkError = error as? NetworkError else {
            return false
        }

        if case .unauthorized = networkError {
            return true
        }

        return false
    }

    func shouldNotifyRefreshFailure(for error: Error) -> Bool {
        if error.isNetworkCancellation {
            return false
        }

        guard let networkError = error as? NetworkError else {
            return true
        }

        if case .unauthorized = networkError {
            return true
        }

        return false
    }

    func reportRefreshFailureIfNeeded(_ error: TokenRefreshFlightError) async throws {
        try Task.checkCancellation()
        guard let authSession else {
            return
        }

        await authSession.handleRefreshFailureIfNeeded(for: error)
    }
}

enum AuthRetryDecision: Sendable {
    case retry(authorizationToken: String)
    case terminalUnauthorized
}

enum ProactiveRefreshResult {
    case none
    case token(String)
    case failed(TokenRefreshFlightError, fallbackToken: String? = nil)

    var token: String? {
        switch self {
        case .none:
            return nil
        case .token(let token):
            return token
        case .failed(_, let fallbackToken):
            return fallbackToken
        }
    }

    var failure: TokenRefreshFlightError? {
        switch self {
        case .none, .token:
            return nil
        case .failed(let error, _):
            return error
        }
    }
}
```

- [ ] **Step 4: Replace auth call sites**

In `NetworkClient+EndpointPipeline.swift`, add this computed helper while the pipeline still lives on `NetworkClient`:

```swift
var authRetryHandler: AuthRetryHandler {
    AuthRetryHandler(authSession: authSession)
}
```

Replace:

```swift
try await refreshTokenBestEffortIfNeeded(
    for: endpoint.destination,
    hasRetriedAfterRefresh: hasRetriedAfterRefresh
)
```

with:

```swift
try await authRetryHandler.refreshTokenBestEffortIfNeeded(
    for: endpoint.destination,
    hasRetriedAfterRefresh: hasRetriedAfterRefresh
)
```

Replace the refreshable unauthorized branch so the pipeline asks for a decision and performs the replay itself:

```swift
case .refreshableUnauthorized(let unauthorizedBody):
    let decision = try await authRetryHandler.retryDecisionAfterUnauthorized(
        unauthorizedBody: unauthorizedBody,
        hasRetriedAfterRefresh: hasRetriedAfterRefresh,
        proactiveRefreshFailure: proactiveRefresh.failure
    )
    switch decision {
    case .retry(let authorizationToken):
        try Task.checkCancellation()
        do {
            return try await execute(
                endpoint,
                progressRelay: progressRelay,
                hasRetriedAfterRefresh: true,
                authorizationTokenOverride: authorizationToken,
                context: context,
                attempt: attempt + 1
            )
        } catch let error as NetworkError {
            throw LoggedRetryAttemptError(underlying: error)
        } catch {
            throw error
        }
    case .terminalUnauthorized:
        try enforceResponseBodyLimit(
            endpoint.responseBodyLimit,
            byteCount: unauthorizedBody.originalByteCount
        )
        throw EndpointFailureClassifier().unauthorizedError(from: unauthorizedBody)
    }
```

Remove these moved functions from `NetworkClient+EndpointPipeline.swift`:

```swift
refreshTokenBestEffortIfNeeded
handleRefreshableUnauthorizedFailure
refreshAndRetryIfPossible
handleRefreshFailure
shouldNotifyRefreshFailure
shouldNotifyCommitFailureAsRefreshFailure
reportRefreshFailureIfNeeded
```

Remove `AuthRetryTokenContext`; the retry decision carries the authorization token string.

- [ ] **Step 5: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testAuthRetryHandlerDoesNotReplayRequestsDirectly
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpoint401BodyLimitDoesNotBlockRefreshRetry
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpointRetryUnauthorizedBodyLimitThrowsResponseTooLarge
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpointRetryUnauthorizedNotifiesOnceAndSurfacesRetryBody
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpointRetryUnauthorizedLogsTerminalFailureOnceAndSurfacesOriginalError
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testCancelledSendAfterUnauthorizedDoesNotRefreshRetryOrNotify
```

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/AuthRetryHandler.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: extract auth retry handler"
git add Packages/MavioNetwork
git commit -m "chore: integrate auth retry handler extraction"
```

---

### Task 6: Move Send Orchestration Into EndpointPipeline

**Files:**
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointRequestPreparer.swift`
- Create: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing final architecture guard**

Add this test near the source-shape tests.

```swift
func testNetworkClientEndpointPipelineExtensionIsThinDelegationLayer() throws {
    let clientExtensionSource = try packageSource(pathComponents: ["Core", "NetworkClient+EndpointPipeline.swift"])
    let endpointPipelineSource = try packageSource(pathComponents: ["Core", "EndpointPipeline.swift"])
    let requestPreparerSource = try packageSource(pathComponents: ["Core", "EndpointRequestPreparer.swift"])
    let progressRelaySource = try packageSource(pathComponents: ["Core", "NetworkProgressRelay.swift"])

    XCTAssertTrue(clientExtensionSource.contains("EndpointPipeline("))
    XCTAssertTrue(endpointPipelineSource.contains("struct EndpointPipeline: Sendable"))
    XCTAssertTrue(endpointPipelineSource.contains("func send<Response: Sendable>("))
    XCTAssertTrue(endpointPipelineSource.contains("func execute<Response: Sendable>("))
    XCTAssertTrue(endpointPipelineSource.contains("func perform("))
    XCTAssertTrue(requestPreparerSource.contains("struct EndpointRequestPreparer: Sendable"))
    XCTAssertTrue(requestPreparerSource.contains("func prepare<Response: Sendable>("))
    XCTAssertTrue(progressRelaySource.contains("final class NetworkProgressRelay: @unchecked Sendable"))

    XCTAssertFalse(clientExtensionSource.contains("func execute<Response: Sendable>("))
    XCTAssertFalse(clientExtensionSource.contains("func perform("))
    XCTAssertFalse(clientExtensionSource.contains("func progressCallback("))
    XCTAssertFalse(clientExtensionSource.contains("final class NetworkProgressRelay"))
    XCTAssertFalse(clientExtensionSource.contains("func enforceResponseBodyLimit("))
    XCTAssertFalse(clientExtensionSource.contains("func responseBodyLimitExemptStatusCodes("))
    XCTAssertFalse(clientExtensionSource.contains("func terminalResponseBodyLimitStatusCodes("))
    XCTAssertFalse(clientExtensionSource.contains("func shouldNotifyTerminalRefreshFailure("))
    XCTAssertFalse(clientExtensionSource.contains("func prepare<Response: Sendable>("))
}
```

- [ ] **Step 2: Run the new test and verify it fails**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientEndpointPipelineExtensionIsThinDelegationLayer
```

Expected: FAIL because `EndpointPipeline.swift`, `EndpointRequestPreparer.swift`, and `NetworkProgressRelay.swift` do not exist.

- [ ] **Step 3: Create NetworkProgressRelay**

Move the existing `NetworkProgressRelay` class and `NSLock.withLock` helper from `NetworkClient+EndpointPipeline.swift` into `NetworkProgressRelay.swift`.

```swift
//  NetworkProgressRelay.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

final class NetworkProgressRelay: @unchecked Sendable {
    private let lock = NSLock()
    private var progress: (@Sendable (Double) -> Void)?
    private var isCancelled = false

    init(progress: (@Sendable (Double) -> Void)?) {
        self.progress = progress
    }

    func emit(_ value: Double, queue: DispatchQueue?) {
        let progress = lock.withLock {
            isCancelled ? nil : progress
        }

        guard let progress else {
            return
        }

        guard let queue else {
            progress(value)
            return
        }

        queue.async { [weak self] in
            guard let self else {
                return
            }

            let progress = self.lock.withLock {
                self.isCancelled ? nil : self.progress
            }
            progress?(value)
        }
    }

    func cancel() {
        lock.withLock {
            isCancelled = true
            progress = nil
        }
    }
}

extension NSLock {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
```

- [ ] **Step 4: Create EndpointRequestPreparer and EndpointPipeline**

Create `EndpointRequestPreparer.swift` first. Move the `extension NetworkClient` request preparation code out of `PreparedRequest.swift` into this new internal type. Leave the `PreparedRequest` struct and its marking methods in `PreparedRequest.swift`.

Use this dependency shape:

```swift
//  EndpointRequestPreparer.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

struct EndpointRequestPreparer: Sendable {
    let environment: NetworkEnvironment
    let deviceInfo: any DeviceInfoProviding
    let jsonEncoderFactory: JSONEncoderFactory

    func prepare<Response: Sendable>(
        _ endpoint: Endpoint<Response>,
        authorizationTokenOverride: String? = nil
    ) async throws -> PreparedRequest {
        try Self.validateBodyAllowed(method: endpoint.method, task: endpoint.task)
        let encodedBody = try encodeBody(for: endpoint.task)
        var request = URLRequest(url: try buildURL(for: endpoint))
        request.httpMethod = endpoint.method.rawValue
        request.httpBody = encodedBody?.data
        applyCachePolicy(endpoint.cachePolicy, to: &request)
        request.httpShouldHandleCookies = false
        request.allHTTPHeaderFields = await headers(
            for: endpoint,
            defaultContentType: encodedBody?.contentType,
            authorizationTokenOverride: authorizationTokenOverride
        )
        request = markNonCacheableIfNeeded(request, for: endpoint)

        return PreparedRequest(
            urlRequest: request,
            destination: endpoint.destination,
            task: endpoint.task,
            cachePolicy: endpoint.cachePolicy,
            responseBodyLimit: endpoint.responseBodyLimit
        )
    }
}
```

Move these helper definitions from `PreparedRequest.swift` into `EndpointRequestPreparer.swift` with the same bodies and access levels adapted to the new struct:

```swift
buildURL
headers
applyCachePolicy
mavioClientHeaders
mavioManagedHeaderNames
externalAmbientHeaderNames
ambientHeaderPrefixes
sensitiveCacheBypassHeaderNames
markNonCacheableIfNeeded
containsSensitiveCacheBypassHeader
encodeBody
encode
validateBodyAllowed
```

Keep these private support types and extensions available to `EndpointRequestPreparer` in `PreparedRequest.swift` or move them into `EndpointRequestPreparer.swift` in the same commit:

```swift
EncodedEndpointBody
NetworkDestination.isAuthenticatedMavio
HeaderFields
URLComponents.setQueryItemsEscapingPlus
URLComponents.appendQueryItemsEscapingPlus
```

Create `EndpointPipeline.swift`. Move `execute`, `perform`, `progressCallback`, `enforceResponseBodyLimit`, `responseBodyLimitExemptStatusCodes`, `terminalResponseBodyLimitStatusCodes`, and `shouldNotifyTerminalRefreshFailure` from the `NetworkClient` private extension into `EndpointPipeline`.

Use this dependency shape:

```swift
//  EndpointPipeline.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.
//

import Foundation

struct EndpointPipeline: Sendable {
    let environment: NetworkEnvironment
    let authSession: (any AuthSessionRefreshing)?
    let deviceInfo: any DeviceInfoProviding
    let logger: any NetworkLogging
    let jsonEncoderFactory: JSONEncoderFactory
    let networkSession: NetworkClient.TransportSession
    let retrySleeper: NetworkClient.RetrySleeper

    var eventRecorder: NetworkEventRecorder {
        NetworkEventRecorder(logger: logger)
    }

    var authRetryHandler: AuthRetryHandler {
        AuthRetryHandler(authSession: authSession)
    }

    var requestPreparer: EndpointRequestPreparer {
        EndpointRequestPreparer(
            environment: environment,
            deviceInfo: deviceInfo,
            jsonEncoderFactory: jsonEncoderFactory
        )
    }

    func send<Response: Sendable>(
        _ endpoint: Endpoint<Response>,
        progressRelay: NetworkProgressRelay
    ) async throws -> Response {
        try await execute(
            endpoint,
            progressRelay: progressRelay,
            hasRetriedAfterRefresh: false,
            authorizationTokenOverride: nil,
            context: NetworkRequestContext(),
            attempt: 1
        )
    }
}
```

After adding the dependency shape, move the existing method bodies into this struct and make these exact receiver changes:

```swift
requestPreparer.prepare(
    endpoint,
    authorizationTokenOverride: authorizationTokenOverride ?? refreshedToken
)
```

Preserve the existing `PreparedRequest` construction, URL encoding, header filtering, cache marker, and cookie behavior exactly.

- [ ] **Step 5: Thin the public extension**

Replace the body of `NetworkClient.send` with this delegation:

```swift
func send<Response: Sendable>(
    _ endpoint: Endpoint<Response>,
    progress: (@Sendable (Double) -> Void)? = nil
) async throws -> Response {
    let progressRelay = NetworkProgressRelay(progress: progress)
    defer { progressRelay.cancel() }

    let pipeline = EndpointPipeline(
        environment: environment,
        authSession: authSession,
        deviceInfo: deviceInfo,
        logger: logger,
        jsonEncoderFactory: jsonEncoderFactory,
        networkSession: networkSession,
        retrySleeper: retrySleeper
    )

    return try await withTaskCancellationHandler {
        try await pipeline.send(endpoint, progressRelay: progressRelay)
    } onCancel: {
        progressRelay.cancel()
    }
}
```

Keep `refreshTokenIfNeeded` in `NetworkClient+EndpointPipeline.swift` unless the implementer can move it without changing public behavior. This task is complete when send orchestration is no longer in the extension.

- [ ] **Step 6: Remove old private implementation from the extension**

Delete these moved definitions from `NetworkClient+EndpointPipeline.swift`:

```swift
execute
perform
progressCallback
enforceResponseBodyLimit
responseBodyLimitExemptStatusCodes
terminalResponseBodyLimitStatusCodes
shouldNotifyTerminalRefreshFailure
NetworkProgressRelay
NSLock.withLock
LoggedRetryAttemptError
```

If `LoggedRetryAttemptError` is still required by the moved `EndpointPipeline`, keep it private in `EndpointPipeline.swift`.

- [ ] **Step 7: Run focused tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientEndpointPipelineExtensionIsThinDelegationLayer
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testEndpointResponseBodyLimitIsPassedToDataTransport
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkClientSendStopsStreamingDataAtEndpointResponseBodyLimit
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testCancellationErrorDoesNotInvokeRetrySleeper
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpointConcurrentRequestsRetryWithNewToken
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests/testRefreshableEndpointRetryWithOverrideSkipsProactiveTokenReuse
```

Expected: PASS.

- [ ] **Step 8: Commit**

```bash
git -C Packages/MavioNetwork add Sources/MavioNetwork/Core/EndpointPipeline.swift Sources/MavioNetwork/Core/EndpointRequestPreparer.swift Sources/MavioNetwork/Core/NetworkProgressRelay.swift Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift Sources/MavioNetwork/Core/PreparedRequest.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git -C Packages/MavioNetwork commit -m "refactor: move send orchestration into endpoint pipeline"
git add Packages/MavioNetwork
git commit -m "chore: integrate endpoint pipeline objectification"
```

---

### Task 7: Final Verification and Review

**Files:**
- Modify only if final review finds behavior-neutral naming or source-shape cleanup.
- Test: full package and app verification.

- [ ] **Step 1: Run package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all tests pass.

- [ ] **Step 2: Run app build-for-testing**

Run:

```bash
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```

Expected: `** TEST BUILD SUCCEEDED **`.

- [ ] **Step 3: Run diff hygiene checks**

Run:

```bash
git -C Packages/MavioNetwork diff --check
git diff --check
git status --short
git -C Packages/MavioNetwork status --short
```

Expected:

- diff checks produce no output and exit `0`
- status shows only intentional committed changes or a clean tree

- [ ] **Step 4: Subagent implementation review**

Dispatch final review agents with these roles:

- Spec compliance reviewer: compare implementation against `docs/superpowers/specs/2026-06-23-network-pipeline-objectification-phase-b-design.md`.
- Network correctness reviewer: audit auth replay, body limit ordering, transport retry, cancellation, and logging attempt semantics.
- Code quality reviewer: audit file boundaries, visibility, naming, duplication, and public API drift.

Expected: no P0, P1, or P2 findings. Fix any P0, P1, or P2 finding with a new focused commit and rerun the relevant tests.

- [ ] **Step 5: Commit final cleanup if review changed code**

If review fixes changed files, commit them:

```bash
git -C Packages/MavioNetwork add Sources Tests
git -C Packages/MavioNetwork commit -m "chore: finalize endpoint pipeline objectification"
git add Packages/MavioNetwork
git commit -m "chore: integrate endpoint pipeline final review fixes"
```

If review required no code changes, do not create an empty commit.
