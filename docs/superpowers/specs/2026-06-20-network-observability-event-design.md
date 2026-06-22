# Network Observability Event Design

## Goal

Replace the string-oriented network logging event with a structured, privacy-first observation event that improves transport and decoding failure diagnostics without exposing URL paths, query keys, query values, headers, or response bodies.

## Scope

This is a breaking change to `MavioNetwork.NetworkLogging`.

In scope:
- Introduce `NetworkObservationEvent` as the public logging event.
- Change `NetworkLogging.log(_:)` to accept `NetworkObservationEvent`.
- Remove dependence on a raw/redacted URL string in logged events.
- Add structured URL observation containing only scheme, host, port, path segment count, query item count, and fragment presence.
- Add structured failure observation for transport, decoding, HTTP/backend/unauthorized, invalid request/URL/response, file not found, cancellation, and unknown failures.
- Preserve the current request/response/failure/cancellation/refreshDiagnostic lifecycle.
- Update `AppNetworkLogger` and tests.

Out of scope:
- Metrics, tracing, OSLog signposts, span propagation, external telemetry SDKs.
- Emitting raw URL path, query key, query value, header values, or response body snippets.
- Stable path hashing in this first pass. It can be added later after an explicit privacy review.

## Public API

`NetworkLogging` becomes:

```swift
public protocol NetworkLogging: Sendable {
    func log(_ event: NetworkObservationEvent)
}
```

`NetworkObservationEvent` contains:

```swift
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
}
```

Request observation contains method and URL metadata only. URL observation must not store raw path, raw query names, or raw query values.

Failure observation contains a category plus structured diagnostics. Its description is safe to include in logs because it only uses bounded and sanitized metadata.

## Privacy Rules

Logged observation events must not contain:
- URL path text, including upload session IDs, resource IDs, filenames, user IDs, or route names.
- Query item names or values.
- Header values.
- Response body text.
- Backend error message text.
- Access tokens, API keys, cookies, upload IDs, signatures, authorization values.

Logged observation events may contain:
- Request ID.
- Attempt number.
- HTTP method.
- URL scheme.
- URL host.
- URL port.
- Path segment count.
- Query item count.
- Fragment presence.
- HTTP status code.
- Duration.
- Error category.
- Transport error code/domain metadata.
- Decoding error kind, coding path, and bounded sanitized debug description.
- Retained body byte counts and truncation flag.

## Failure Diagnostics

Transport failures should expose:
- Underlying Swift error type.
- `URLError.Code` when applicable.
- NSError domain and code.

Decoding failures should expose:
- Underlying Swift error type.
- Decoding error kind (`typeMismatch`, `valueNotFound`, `keyNotFound`, `dataCorrupted`, or `unknown`).
- Coding path joined by dots, or an empty path marker.
- Bounded sanitized debug description.
- HTTP status code.
- Retained body byte count, original body byte count, and truncation flag.

HTTP/backend/unauthorized failures should preserve current retained body metadata and backend code summary while continuing to omit backend message text and response body text.

## Data Flow

`NetworkClient+EndpointPipeline` builds request observations from the prepared `URLRequest` and logs:
- `request` before performing the network call.
- `response` after a successful HTTP response is received.
- `failure` for transport, HTTP, backend, unauthorized, and decode failures.
- `cancellation` when cancellation is observed.
- `refreshDiagnostic` when proactive refresh failed but request execution continues.

`ResponseDecoder` may keep wrapping raw decoder errors as `NetworkError.decodingFailed`. The pipeline is responsible for adding HTTP response and body metadata before logging/throwing decode failures.

## Compatibility

The old `NetworkLogEvent` should be removed or reduced to a compatibility type only if needed by tests. Production logging should use `NetworkObservationEvent`.

App wiring must update `AppNetworkLogger` to log the new structured fields. It should keep sensitive values private in OSLog, but correctness must not rely on OSLog privacy annotations because tests and custom loggers receive the public event values directly.

## Test Requirements

Tests must verify:
- Request, response, and failure descriptions do not include raw URL path, query key, or query value.
- Sensitive header values are not present in observation descriptions.
- Known upload URL path/session tokens are not present; no raw path appears at all.
- Transport failures include URL error code and NSError domain/code.
- Decoding failures include status code, body byte metadata, decoding kind, and coding path/debug context without response body text.
- HTTP/backend failure diagnostics still include status/body metadata and backend code without backend message text.
- `AppNetworkLogger` compiles and consumes `NetworkObservationEvent`.

## Self-Review

- No placeholders remain.
- The public logging API change is explicit and intentionally breaking.
- URL privacy and observability requirements do not conflict: diagnostics use metadata, not raw URL strings.
- Scope is narrow enough for a single implementation plan split into TDD vertical slices.
