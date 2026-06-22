> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-p2-p3-hardening-design.md`, `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Follow-up Hardening Design

## Goal

Complete the follow-up hardening pass for the network framework after review: remove GCS-specific success coupling from the generic pipeline, prevent empty-response regressions, close unsafe public/background APIs, and add focused tests for behavior touched by this round.

## Decisions

- `.empty` uses narrow compatible semantics. It accepts zero bytes, whitespace-only bodies, JSON `null`, and JSON empty object `{}`. It rejects arrays, non-empty objects, text, and any other non-empty payload.
- GCS 308 behavior is modeled with pure data `AcceptableStatusCodes`, not decoder capability flags or closure-based success predicates.
- The generic network pipeline must not know GCS `308`, `Range`, or resumable upload semantics.
- GCS upload/check endpoints own their protocol-specific validation in custom decoders.
- Background upload session APIs are sealed for this round. The current implementation is incomplete for true background transfer recovery and must not remain publicly usable as a half-supported capability.
- GET and DELETE requests with `NetworkTask.body` fail fast during request preparation. The rule does not affect `.plain`, `.uploadData`, or `.uploadFile`.
- Request JSON encoding becomes a client-wide dependency via `JSONEncoderFactory`. It is not moved to `RequestBody.json` or endpoint-level configuration.
- `X-Client-Time` keeps the same output format but stops allocating a new `ISO8601DateFormatter` for every request.
- Refresh control flow is not refactored into a state machine in this round. Only `refreshTokenIfNeeded()` coverage and a short comment around the existing `-> Never` dependency are added.
- URLQueryEncoder/FormURLEncoder matrix expansion and refresh state-machine refactor are separate technical debt issues.

## Architecture

### Acceptable Status Codes

Add `AcceptableStatusCodes` as a small `Sendable, Equatable` value type under `Packages/MavioNetwork/Sources/MavioNetwork/Core/AcceptableStatusCodes.swift`.

It stores an ordered array of `ClosedRange<Int>` and exposes:

- `.success` for `200...299`
- `.only(_:)`
- `.range(_:)`
- `.adding(_:)`
- `contains(_:)`

Tests assert behavior through `contains(_:)`, not structural equality, because different construction orders can represent the same acceptance behavior but compare differently.

### Endpoint Success Modeling

`Endpoint<Response>` gains:

```swift
public var acceptableStatusCodes: AcceptableStatusCodes
```

The initializer adds:

```swift
acceptableStatusCodes: AcceptableStatusCodes = .success
```

Default endpoint behavior remains byte-for-byte compatible for normal success/failure classification because `.success` preserves the old `2xx` success boundary.

### Response Decoder

`ResponseDecoder` keeps the unified closure shape:

```swift
@Sendable (HTTPURLResponse, Data) throws -> Response
```

Delete `isBodyOnlyDecoder`. Do not replace it with `responseAccess`, `requiresResponseMetadata`, `decoderNeedsHeaders`, or any equivalent capability marker. Every decoder already can read `HTTPURLResponse`; whether it chooses to use headers is decoder implementation detail.

### Pipeline

The pipeline uses:

```swift
endpoint.acceptableStatusCodes.contains(httpResponse.statusCode)
```

as the only success gate.

Remove generic GCS upload success helpers:

- `treatsAsSuccessfulUploadResponse(_:data:)`
- `requiresHeaderAwareUploadDecoder`
- special `308 + empty body` branch

For acceptable non-2xx statuses such as `308`, the normal decode path runs. The endpoint decoder is responsible for interpreting that response.

### Network Task

Remove `UploadResponsePolicy` and `.gcsResumableChunk`.

`UploadOptions` keeps only progress dispatch configuration:

```swift
public struct UploadOptions: Sendable, Equatable {
    public var progressCallbackQueue: DispatchQueue?
    public static let standard = UploadOptions()
    public init(progressCallbackQueue: DispatchQueue? = nil)
}
```

Equality compares queue identity.

### GCS Endpoints

GCS resumable/check endpoints specify:

```swift
acceptableStatusCodes: .success.adding(308)
```

Their custom decoder handles:

- `308 + empty body + valid Range` as incomplete upload progress
- `308 + non-empty body` as `NetworkError.invalidResponse`
- `200/201 + valid completion body` as complete upload
- `4xx/5xx` as generic pipeline failures because those statuses are not acceptable

No GCS-specific status, header, or body rule remains in the core pipeline or `NetworkTask`.

### Empty Responses

`.empty` accepts only:

- `Data()` or zero bytes
- bytes that decode to whitespace-only UTF-8
- JSON `null`
- JSON empty object `{}`

It rejects:

- `[]`
- non-empty object
- strings
- numbers
- arbitrary text
- malformed JSON after non-whitespace content

This preserves compatibility with backend variants that serialize empty responses while keeping accidental bodies visible.

### Request Preparation

Add:

```swift
case invalidRequest(reason: String)
```

to `NetworkError`.

At the top of `NetworkClient.prepare`, validate:

- `.get + .body` throws `.invalidRequest`
- `.delete + .body` throws `.invalidRequest`
- `.post/.put/.patch + .body` remains allowed
- `.plain`, `.uploadData`, and `.uploadFile` are unaffected for all methods

The error reason is English.

### JSON Encoding And Client Time

Add `JSONEncoderFactory` in its own file:

```swift
public struct JSONEncoderFactory: Sendable {
    public static let `default` = JSONEncoderFactory { JSONEncoder() }
    public let makeEncoder: @Sendable () -> JSONEncoder
}
```

`NetworkClient` stores `jsonEncoderFactory` and all three initializers accept:

```swift
jsonEncoderFactory: JSONEncoderFactory = .default
```

after `logger`.

`PreparedRequest.encode(.json)` uses `jsonEncoderFactory.makeEncoder()`. Scope is limited to request body JSON encoding. Do not use this factory for BackendError, `detail(as:)`, response decoding, or form encoding.

`PreparedRequest.swift` defines a file-level cached `ISO8601DateFormatter` and `mavioClientHeaders()` uses it for `X-Client-Time`.

### Background Upload Session

Current background upload creation lacks the delegate and app relaunch recovery surface required for reliable background transfers. This round seals that API rather than documenting a hazardous half-feature.

Mark both:

- `URLSessionNetworkSession.makeBackgroundUploadSession(identifier:isDebugMode:)`
- `MavioAPIClient.createBackgroundUploadSession(identifier:)`

as unavailable with an explanatory message. Do not merely add documentation while leaving them callable. Keep any future true background upload as a separate feature with task persistence, delegate handling, relaunch reconnect, progress restoration, and identifier strategy.

## Testing

### Package Tests

Add or update tests in `Packages/MavioNetwork/Tests/MavioNetworkTests`.

Required coverage:

- `AcceptableStatusCodes`
  - `.success` contains 200 and 299, excludes 300 and 308
  - `.success.adding(308)` contains 308
  - `.only(204)` contains only 204
  - `.range(200...206)` contains 206 and excludes 207
- Pipeline default success behavior
  - 200/204/299 decode successfully by default
  - 308 fails for standard endpoints
  - 4xx/5xx keep existing failure mapping
- `.empty`
  - accepts zero bytes, whitespace-only, `null`, `{}`
  - rejects `[]`, non-empty object, text
- Request preparation
  - GET + `.body(.json(...))` throws `.invalidRequest`
  - DELETE + `.body(.json(...))` throws `.invalidRequest`
  - POST/PUT/PATCH + `.body` build normally
  - GET + `.plain` builds normally
  - GET + `.uploadData` is not blocked, with test name explicitly stating only `.body` is forbidden
- JSON encoding and client time
  - default `.body(.json(...))` output matches plain `JSONEncoder`
  - injected snake_case encoder affects request body
  - `X-Client-Time` remains parseable by `ISO8601DateFormatter`
  - `.form` behavior remains unchanged
- Upload file path
  - real `.uploadFile` progress uses file size as denominator
  - missing upload file falls back without crashing progress reporting
  - external `.uploadFile` 401 maps to `.httpStatus`
- `refreshTokenIfNeeded()`
  - current valid token returns without refresh
  - nearly expired token refreshes and returns new token
  - missing token provider throws the current unauthorized error
  - refresh failure propagates the current refresh error without calling `onRefreshFailed()`

### App Tests

Update `MavioTests/NetworkWiringTests.swift` for GCS/Gemini endpoint construction and GCS decoder behavior.

Required coverage:

- GCS endpoints no longer use `.gcsResumableChunk`
- GCS endpoints specify `.success.adding(308)`
- `308 + empty body + valid Range` returns incomplete/persisted offset
- `308 + non-empty body` throws `.invalidResponse`
- `200/201 + completion body` returns complete
- `4xx/5xx` remains failure through generic pipeline
- URL validation behavior remains unchanged
- Gemini file/data upload behavior remains unchanged

## Verification

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency
```

Run:

```bash
xcodebuild test -project /Users/leoqin/Developer/Mavio/mavio_ios/Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO
```

Run:

```bash
rg -n "gcsResumableChunk|isBodyOnlyDecoder|requiresHeaderAware|Thread\\.sleep|progressQueue|makeBackgroundUploadSession\\(" /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork /Users/leoqin/Developer/Mavio/mavio_ios/Mavio /Users/leoqin/Developer/Mavio/mavio_ios/MavioTests
```

Expected grep result:

- No `gcsResumableChunk`
- No `isBodyOnlyDecoder`
- No `requiresHeaderAware`
- No `Thread.sleep`
- No old `progressQueue`
- Background upload session only appears in unavailable declarations or tests that assert it is sealed

## Deferred Issues

- Refresh retry/logout chain state-machine refactor.
- URLQueryEncoder/FormURLEncoder broader negative/configuration matrix.
- RequestBuilder extraction.
- Per-endpoint request JSON encoder customization.
- Complete true background upload support.
