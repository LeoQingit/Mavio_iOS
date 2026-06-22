> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-p2-p3-final-remediation-design.md`, `docs/superpowers/specs/2026-06-19-network-p2-p3-hardening-design.md`, `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Error Model Design

## Goal

Mavio backend errors use one unified response shape:

```json
{
  "code": "MissingRequiredSignUpItem",
  "detail": {
    "items": ["FirstName", "Email"]
  },
  "msg": "missing required sign-up items: [\"FirstName\", \"Email\"]"
}
```

The networking layer must preserve this structure without embedding business-specific error rules. `code` is a unique backend error identifier, `msg` is the user-facing description, and `detail` is code-specific structured data.

## Model

Introduce a backend error model:

```swift
public struct BackendError: Codable, Sendable, Equatable {
    public let code: String
    public let detail: JSONValue?
    public let msg: String
}
```

`detail` is represented by a small `JSONValue` enum that can store objects, arrays, strings, integers, doubles, booleans, and null. This keeps the package business-agnostic while preserving the full backend payload.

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

`JSONValue` must be implemented with `Codable`/`JSONDecoder`, not `JSONSerialization`. Numeric decoding should try `Int` before `Double` so 64-bit identifiers and counters are not rounded through floating-point storage.

`BackendError` should expose a typed helper:

```swift
public func detail<T: Decodable>(as type: T.Type, decoder: JSONDecoder = JSONDecoder()) throws -> T
```

Most callers can use `msg` as a fallback description. Product-facing UI should prefer app-layer localization by `code`, and screens that need richer behavior can switch on `code` and decode `detail` into their own DTO.

## NetworkError

Refine `NetworkError` so transport failures and backend business failures are distinct:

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

`unauthorized` is the only terminal representation for a Mavio API `401 Unauthorized` after token refresh is unavailable or exhausted. It preserves the optional backend error envelope while keeping Mavio authentication failure as a strong, typed signal. Mavio API `401` responses that pass through the refresh path must not be represented as `.backend` or `.httpStatus`.

`errorDescription` for `.backend` returns `BackendError.msg` as a fallback. `errorDescription` for `.unauthorized` may return its backend `msg` when present, but app-level auth flow should be driven by the case itself rather than by the string. Non-backend transport errors should use stable semantic fallback descriptions, not numbered strings such as `"Something went wrong -4"`.

`BackendError` and `JSONValue` should be `Sendable` and `Equatable`. `NetworkError` itself should not try to be fully `Equatable`, because `requestFailed(Error)` and `decodingFailed(Error)` carry arbitrary underlying errors. Tests should pattern-match `NetworkError` and compare the structured associated values that matter.

## Failure Handling

For non-2xx Mavio API responses handled by `NetworkClient`:

1. `401 Unauthorized` remains the only token-refresh trigger.
2. If refresh is possible and the request has not already retried, refresh and retry once through the existing single-flight coordinator.
3. If refresh is not possible because the request opted out of refresh or no token provider is installed, throw `.unauthorized(decodedBackendError, data: data)` without calling `onRefreshFailed()`.
4. If refresh is actually attempted and then fails after the configured attempts, or the retried request receives another `401`, notify `onRefreshFailed()` through the existing de-duplicated path and throw `.unauthorized(decodedBackendError, data: data)`.
5. Non-401 failures go through the shared failure parser.
6. Try decoding `BackendError` from the response body.
7. If decoding succeeds, throw `.backend(error, statusCode: data:)`.
8. If decoding fails, throw `.httpStatus(statusCode:data:)` with the raw response body.

Put backend-error decoding and generic body-to-error mapping in pure helpers with no authentication, refresh, retry, or logging side effects:

```swift
func decodeBackendError(from data: Data, decoder: JSONDecoder = JSONDecoder()) -> BackendError?

extension NetworkError {
    public static func fromHTTPFailure(
        statusCode: Int,
        data: Data,
        decoder: JSONDecoder = JSONDecoder()
    ) -> NetworkError
}
```

`fromHTTPFailure` has no special authentication semantics. On the Mavio API path, `handleFailure` intercepts `401` before calling this helper and owns terminal `.unauthorized` assembly because it has the response body and refresh/retry context. Third-party paths such as GCS uploads may pass any non-2xx status code, including `401`, into `fromHTTPFailure`; those failures map only to `.backend` or `.httpStatus` and must not imply Mavio logout.

Upload failures should use `fromHTTPFailure` so standard backend-shaped errors are still exposed consistently when present. Current upload tasks target third-party upload URLs such as GCS and do not participate in Mavio token refresh, so upload `401` is a generic HTTP failure, not `.unauthorized`.

## Compatibility

`NetworkErrorModel` can temporarily remain as:

```swift
public typealias NetworkErrorModel = BackendError
```

This preserves source compatibility for the green host and old facade aliases at the type level. The `detail` shape changes from the old hard-coded `Detail(reason:)` to `JSONValue`, so any `.detail.reason` access must be migrated. The old `.customError` case should be removed and its callers migrated to `.backend`; keeping both long-term would make the error surface ambiguous. The old `.tokenExpired` case should also be removed from the Mavio API HTTP failure surface; Mavio API `401` terminal failures are represented by `.unauthorized`.

## Tests

Add tests for:

- `BackendError` decoding preserves `code`, `msg`, and arbitrary `detail`.
- typed `detail(as:)` decodes `{ "items": [...] }`.
- Mavio API `401 Unauthorized` is the only token-refresh trigger; a terminal Mavio API `401` is surfaced as `.unauthorized`.
- Mavio API `401` on the refresh path is never surfaced as `.backend` or `.httpStatus`.
- a non-401 `JWTError` body is surfaced as `.backend`.
- non-JSON failure body becomes `.httpStatus`.
- upload failure with standard backend error becomes `.backend`.
- third-party upload `401` becomes `.httpStatus(statusCode: 401, data:)`, not `.unauthorized`.
- Mavio API request `401` with a standard backend body becomes `.unauthorized(backend, data:)` only after refresh is unavailable or exhausted.
- `localizedDescription` for `.backend` returns `msg`.
- `detail` containing a 64-bit integer round-trips without precision loss.
- backend-shaped JSON missing required `code` or `msg` falls back to `.httpStatus`.
> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md` and `docs/MavioNetworkWiringNotes.md`.
