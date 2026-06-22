> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-p2-p3-hardening-design.md`, `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Architecture Redesign

## Goal

Rebuild `MavioNetwork` as a green, coherent networking framework around one typed endpoint model and one execution pipeline. The public API should make Mavio API requests, external direct requests, JSON bodies, uploads, response decoding, authentication refresh, and error mapping explicit without exposing invalid combinations.

This redesign intentionally does not preserve the old public surface. The old `NetworkRequest` protocol, `UploadClient`, `UploadRequest`, upload convenience methods, `customResponse`, `usesDefaultHeaders`, and per-request session override are removed from the green architecture.

## Design Principles

The framework should prefer typed, value-based request descriptors over protocol-heavy request objects. A caller should be able to understand a request by reading one `Endpoint<Response>` value.

Security boundaries must be represented by types, not by comments or by independent flags that can conflict. A third-party upload URL must not be able to accidentally request Mavio authentication, Mavio default headers, Mavio token refresh, or Mavio `.unauthorized` semantics.

Upload is not a second networking stack. Upload is a `NetworkTask` executed by the same pipeline as data requests, with upload-specific options attached to upload tasks only.

Mavio backend errors are Mavio-specific. External provider failures must not be globally parsed as `BackendError`.

## Core Public API

The single public request descriptor is:

```swift
public struct Endpoint<Response>: Sendable {
    public var destination: NetworkDestination
    public var method: HTTPMethod
    public var queryItems: [URLQueryItem]
    public var headers: [String: String]
    public var task: NetworkTask
    public var responseDecoder: ResponseDecoder<Response>
}
```

The single public execution entry is:

```swift
public struct NetworkClient: Sendable {
    public func send<Response>(
        _ endpoint: Endpoint<Response>,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> Response
}
```

There is no separate public upload client. File upload and data upload are expressed by `NetworkTask`.

## Destination And Mavio Paths

Destination combines host ownership and Mavio authentication policy so invalid combinations cannot be represented.

```swift
public enum NetworkDestination: Sendable {
    case mavio(path: MavioPath, auth: MavioAuthPolicy)
    case external(URL)
}
```

```swift
public enum MavioAuthPolicy: Sendable {
    case refreshable
    case noRefresh
    case none
}
```

Mavio paths are not raw strings in endpoint definitions. Fixed business paths should be represented by enums that convert into `MavioPath`; dynamic Mavio paths are explicitly marked with `MavioPath.dynamic`.

```swift
public struct MavioPath: Sendable, Equatable, Hashable {
    public let value: String

    public static func dynamic(_ path: String) throws -> MavioPath
}
```

```swift
public protocol MavioPathConvertible: Sendable {
    var mavioPathValue: String { get }
}

public extension MavioPathConvertible {
    var mavioPath: MavioPath {
        MavioPath(validatedStaticPath: mavioPathValue)
    }
}
```

The package may provide core paths that are part of the framework-level auth flow:

```swift
public enum MavioCorePath: String, MavioPathConvertible {
    case currentUser = "/users/me"
    case refreshToken = "/users/me/.refresh-token"

    public var mavioPathValue: String { rawValue }
}
```

App and feature modules can define their own fixed path enums:

```swift
public enum UserAPIPath: MavioPathConvertible {
    case me
    case profile(userID: String)

    public var mavioPathValue: String {
        switch self {
        case .me:
            return "/users/me"
        case .profile(let userID):
            return "/users/\(userID)"
        }
    }
}
```

`MavioPathConvertible.mavioPath` is implemented by the package and validates the `mavioPathValue` using the same path-only rules as dynamic paths. The `validatedStaticPath` initializer is not part of the public endpoint-building surface; it exists so the package extension can convert fixed path enums into `MavioPath`. Invalid fixed paths are developer errors and should fail fast in debug builds. This keeps raw strings concentrated inside path enums while preventing endpoint definitions from passing arbitrary strings directly into `NetworkDestination`.

`MavioPath.dynamic` is for unlisted Mavio-domain paths only. It must normalize a missing leading slash and reject empty strings, complete URLs, URL schemes, and hosts. `MavioPath.dynamic("experiments/123")` becomes `/experiments/123`; `MavioPath.dynamic("https://example.com")` is invalid. External full URLs are represented only by `.external(URL)`.

## Destination Semantics

`.mavio(path:auth:)` uses `NetworkEnvironment.baseURL` plus the `MavioPath` value. It receives Mavio client headers. Its auth policy decides whether to include Authorization and whether to run refresh logic.

`.external(URL)` uses the full URL as-is. It never receives Mavio default headers, Authorization, token refresh, Mavio `.unauthorized`, or Mavio `BackendError` parsing.

The auth policy meanings are:

- `.refreshable`: include Mavio token when available, perform best-effort proactive refresh when nearly expired, refresh and retry once on terminal `401`, and notify refresh failure only after refresh/retry is exhausted.
- `.noRefresh`: include Mavio token when available, but do not proactively refresh and do not retry on `401`.
- `.none`: do not include Authorization. For `.mavio`, still include Mavio client headers. For `.external`, include only endpoint headers.

## Network Task

All request bodies and uploads are represented by `NetworkTask`.

```swift
public enum NetworkTask: Sendable {
    case plain
    case body(RequestBody)
    case uploadFile(URL, options: UploadOptions = .standard)
    case uploadData(Data, options: UploadOptions = .standard)
}
```

Upload-specific behavior lives in upload options so it cannot be applied to ordinary JSON requests.

```swift
public struct UploadOptions: Sendable {
    public var responsePolicy: UploadResponsePolicy

    public static let standard: UploadOptions
    public static let gcsResumableChunk: UploadOptions
}
```

```swift
public enum UploadResponsePolicy: Sendable {
    case standard
    case gcsResumableChunk
}
```

`.gcsResumableChunk` treats `308 Permanent Redirect` with an empty body as a successful upload response. The same `308` is a failure for `.standard`.

## Request Body

`RequestBody` remains a pure HTTP body model and must not contain query items.

```swift
public enum RequestBody: Sendable {
    case data(Data)
    case json(any Encodable & Sendable)
    case form([String: String])
}
```

No-body requests use `NetworkTask.plain`; `RequestBody` only represents actual body payloads. Query parameters stay on `Endpoint.queryItems`. Form body encoding must remain percent-encoded and deterministic.

## Response Decoding

`customResponse(from:data:) -> Response?` is removed. Response handling is explicit through `ResponseDecoder<Response>`.

```swift
public enum ResponseDecoder<Response>: Sendable {
    case json(JSONDecoderFactory = .default)
    case empty
    case rawData
    case custom(@Sendable (HTTPURLResponse, Data) throws -> Response)
}
```

```swift
public struct JSONDecoderFactory: Sendable {
    public static let `default`: JSONDecoderFactory
    public let makeDecoder: @Sendable () -> JSONDecoder
}
```

Decoder semantics:

- `.json`: creates a decoder from `JSONDecoderFactory` and decodes successful response data as JSON.
- `.empty`: decode an empty successful response into the expected empty response type.
- `.rawData`: return raw `Data`.
- `.custom`: the custom decoder must either return `Response` or throw. There is no `nil` fallback into standard decoding.

`ResponseDecoder` stores a decoder factory instead of a mutable `JSONDecoder` instance so `Endpoint<Response>` can remain a Sendable value descriptor. Per-endpoint date, data, or key strategies should be expressed by a factory that creates a fresh decoder for each decode operation.

Header-driven requests such as Gemini upload initialization should use `.custom`. Missing required headers are errors, not signals to silently continue into a different decoder.

## Network Session

`NetworkClient` depends on one injected `NetworkSession`. Callers do not override the session per request.

```swift
public protocol NetworkSession: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)

    func upload(
        for request: URLRequest,
        body: UploadBody,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, HTTPURLResponse)
}
```

```swift
public enum UploadBody: Sendable {
    case file(URL)
    case data(Data)
}
```

`URLSessionNetworkSession` is the default adapter over `URLSession`. Session configuration, debug trust handling, TLS settings, timeouts, and connection limits are configured when constructing the client or session factory, not at each request call site.

`UploadBody` is the execution-level body passed to `NetworkSession`; callers describe uploads through `NetworkTask.uploadFile` or `NetworkTask.uploadData`. The pipeline decides whether to call `data(for:)` or `upload(for:body:progress:)` from `NetworkTask`.

## Pipeline

The `NetworkPipeline` owns execution policy. Its order is:

1. Validate the endpoint model.
2. Build the final URL from `NetworkDestination`.
3. Build headers from destination, auth policy, device info, token, body content type, and endpoint headers.
4. Encode query items and body.
5. Proactively refresh Mavio token only for `.mavio(auth: .refreshable)` when the token is nearly expired; proactive refresh failure is best-effort and does not fail the request.
6. Execute through `NetworkSession`.
7. Apply upload response policy when the task is upload.
8. For Mavio `401`, run refresh and retry according to auth policy.
9. Map terminal failures to `NetworkError`.
10. Decode successful responses with `ResponseDecoder`.

`TokenRefreshCoordinator` remains a single-flight coordinator with the configured maximum refresh attempts. It does not call `onRefreshFailed()` and does not own logout policy. The pipeline triggers the app-provided refresh failure side effect only when a `.mavio(auth: .refreshable)` request has exhausted refresh/retry and reached a terminal Mavio `401`.

## Error Mapping

The refined error model remains:

```swift
public enum NetworkError: Error, LocalizedError {
    case invalidURL
    case requestFailed(Error)
    case invalidResponse
    case decodingFailed(Error)
    case unauthorized(BackendError?, data: Data)
    case backend(BackendError, statusCode: Int, data: Data)
    case httpStatus(statusCode: Int, data: Data)
    case fileNotFound(String)
    case unknown
}
```

Failure mapping is destination-aware:

- `.mavio(..., auth: .refreshable)` terminal `401`: `.unauthorized(decodedBackendError, data:)` after refresh/retry is exhausted and refresh failure side effect has been de-duplicated.
- `.mavio(..., auth: .noRefresh)` `401`: `.unauthorized(decodedBackendError, data:)` without refresh side effects.
- `.mavio(..., auth: .none)` `401`: `.unauthorized(decodedBackendError, data:)` without refresh side effects, because it is still a Mavio-domain authorization failure.
- `.mavio` non-401 non-2xx: try `BackendError`; on success `.backend`, otherwise `.httpStatus`.
- `.external` any non-2xx, including `401` and `403`: `.httpStatus(statusCode:data:)`.

`BackendError` is a Mavio backend envelope and must not be globally parsed for external providers.

## Examples

Mavio authenticated JSON request:

```swift
let endpoint = Endpoint<User>(
    destination: .mavio(path: MavioCorePath.currentUser.mavioPath, auth: .refreshable),
    method: .get,
    queryItems: [],
    headers: [:],
    task: .plain,
    responseDecoder: .json()
)

let user = try await client.send(endpoint)
```

Mavio dynamic path request:

```swift
let path = try MavioPath.dynamic("/experiments/\(experimentID)")
let endpoint = Endpoint<Experiment>(
    destination: .mavio(path: path, auth: .refreshable),
    method: .get,
    queryItems: [],
    headers: [:],
    task: .plain,
    responseDecoder: .json()
)
```

External GCS upload chunk:

```swift
let endpoint = Endpoint<Data>(
    destination: .external(uploadURL),
    method: .put,
    queryItems: [],
    headers: [
        "Content-Length": "\(chunk.count)",
        "Content-Range": contentRange
    ],
    task: .uploadData(chunk, options: .gcsResumableChunk),
    responseDecoder: .rawData
)

let data = try await client.send(endpoint, progress: progressHandler)
```

Gemini header-driven response:

```swift
let endpoint = Endpoint<GeminiUploadInitResponse>(
    destination: .external(geminiUploadURL),
    method: .post,
    queryItems: [],
    headers: geminiHeaders,
    task: .body(.data(metadata)),
    responseDecoder: .custom { response, _ in
        guard let uploadURL = response.value(forHTTPHeaderField: "X-Goog-Upload-URL"),
              let url = URL(string: uploadURL) else {
            throw NetworkError.invalidResponse
        }
        return GeminiUploadInitResponse(uploadURL: url)
    }
)
```

## Removed Public Surface

The green architecture removes:

- `NetworkRequest`
- `UploadRequest`
- `UploadClient`
- `NetworkClient.uploadFile`
- `NetworkClient.uploadData`
- `usesDefaultHeaders`
- `customResponse(from:data:)`
- per-request `session` override on `send`
- independent `url` plus `path` endpoint fields

Any compatibility facade should live in the green host app only if a migration requires it. It should not be part of the redesigned package API.

## File Organization

Recommended package organization:

- `Core/Endpoint.swift`: `Endpoint<Response>`.
- `Core/NetworkDestination.swift`: `NetworkDestination`, `MavioAuthPolicy`, `MavioPath`, `MavioPathConvertible`, `MavioCorePath`.
- `Core/NetworkTask.swift`: `NetworkTask`, `UploadBody`, `UploadOptions`, `UploadResponsePolicy`.
- `Core/ResponseDecoder.swift`: response decoding model and implementation helpers.
- `Core/NetworkPipeline.swift`: prepare, execute, retry, map, decode orchestration.
- `Core/NetworkClient.swift`: public client facade.
- `Session/NetworkSession.swift`: `NetworkSession` protocol and `URLSessionNetworkSession`.
- `Auth/TokenRefreshCoordinator.swift`: single-flight refresh attempt coordination only.
- `Core/NetworkError.swift`: destination-aware error surface and Mavio backend envelope helpers.

## Tests

Add or migrate tests for:

- `MavioPath.dynamic` normalizes missing leading slash.
- `MavioPath.dynamic` rejects empty paths, full URLs, schemes, and hosts.
- fixed path enums convert to `MavioPath`.
- `.external` requests do not include Mavio default headers or Authorization.
- `.mavio(auth: .refreshable)` includes Mavio client headers and Authorization when a token exists.
- `.mavio(auth: .none)` includes Mavio client headers and omits Authorization.
- `.external` `401` maps to `.httpStatus`, never `.unauthorized`.
- `.external` backend-shaped JSON still maps to `.httpStatus`.
- `.mavio` non-401 backend-shaped JSON maps to `.backend`.
- `.mavio` terminal `401` maps to `.unauthorized`.
- proactive refresh failure is swallowed for `.mavio(auth: .refreshable)`.
- refresh/retry failure notifies `onRefreshFailed()` once.
- `.mavio(auth: .noRefresh)` does not refresh on `401`.
- upload `308` with empty body succeeds only for `.gcsResumableChunk`.
- upload `308` with empty body fails for `.standard`.
- `.custom` response decoder throws when required headers are missing.
- old `customResponse -> nil fallback` behavior no longer exists.
- client initialization uses the injected `NetworkSession`; `send` has no session override.

## Non-Goals

This redesign does not turn `MavioNetwork` into a general-purpose HTTP framework. It remains a Mavio-focused package with first-class Mavio destination, Mavio auth, Mavio backend error envelope, and safe external direct-request support.

This redesign does not preserve old source compatibility inside the package. The host app may define temporary compatibility wrappers, but the package API should stay green and centered on `Endpoint<Response>`.
