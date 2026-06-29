# Android Network Framework Port Design

> Initial Android port historical record. Do not execute as current backlog; the sibling Android repo now exists and has later parity, strict-review, and CI hardening history. Use Android source plus final verification issues as current truth.

## Goal

Build an Android/Kotlin implementation of the current Mavio iOS network framework under the sibling directory `/Users/leoqin/Developer/Mavio/mavio_android`.

The Android implementation must preserve iOS network semantics one-for-one while using platform-native Kotlin and OkHttp implementation patterns. The port is contract-first: behavior, safety boundaries, request/response semantics, auth refresh, retry, logging, body limits, and endpoint factories must match the current iOS baseline rather than copying Swift file shapes line-by-line.

## Approved Strategy

Use a full contract-first port:

- Create an independent Gradle project in `/Users/leoqin/Developer/Mavio/mavio_android`.
- Implement the reusable network framework as a pure Kotlin/JVM library module.
- Implement real OkHttp transport in the first version, not a fake-only model layer.
- Include app glue and business endpoint factories in the first version.
- Preserve current iOS behavior for NET-1 and R3:
  - HTTP 429/503/`Retry-After` do not trigger automatic retry by default.
  - Empty/204 responses are decoder-owned: JSON empty body fails, empty decoder accepts compatible empty bodies.
- Preserve current iOS protocol-header behavior. Do not unilaterally tighten Android handling of `Content-Length`, `Transfer-Encoding`, `Connection`, or related protocol-level headers; adjust both platforms together in a later coordinated change.
- Do not expose a public raw request transport API on Android. All production traffic must go through `Endpoint` and `NetworkClient.send`.

## Gradle Project Layout

The Android repository starts as an independent Gradle project:

```text
mavio_android/
  settings.gradle.kts
  build.gradle.kts
  gradle/
  mavio-network/
    build.gradle.kts
    src/main/kotlin/com/mavio/network/...
    src/test/kotlin/com/mavio/network/...
  mavio-app-networking/
    build.gradle.kts
    src/main/kotlin/com/mavio/app/networking/...
    src/main/kotlin/com/mavio/app/requests/...
    src/main/kotlin/com/mavio/app/domain/...
    src/test/kotlin/com/mavio/app/...
```

`mavio-network` is a Kotlin/JVM module. It must not depend on Android framework APIs such as `Context`, `Build`, lifecycle classes, resources, or instrumentation.

`mavio-app-networking` is a thin Kotlin/JVM app glue and test host module. It contains Android-app-facing wiring and placeholder session/domain state that mirrors the current green iOS host.

## Module Responsibilities

### `:mavio-network`

Package: `com.mavio.network`

Responsibilities:

- Core networking:
  - `NetworkClient`
  - `Endpoint`
  - `NetworkDestination`
  - `MavioPath`
  - `ExternalDestination`
  - `HTTPMethod`
  - `HTTPStatusCode`
  - `AcceptableStatusCodes`
  - `NetworkTask`
  - `RequestBody`
  - `ResponseDecoder`
  - `ResponseBodyLimit`
  - `NetworkError`
- Request preparation:
  - URL building
  - query encoding
  - body encoding
  - Mavio client headers
  - header filtering
  - cache policy markers
- Transport:
  - internal OkHttp request execution
  - streaming response collection
  - upload data/file request bodies
  - progress reporting
  - cancellation mapping
- Auth and retry:
  - `AuthSessionRefreshing`
  - auth access context provider interfaces
  - `CoordinatedAuthSession`
  - token refresh single-flight
  - 401 replay
  - transport retry policy
- Security:
  - HTTPS-only external destination validation
  - literal-host SSRF filtering
  - path traversal safety
  - same-origin redirect/cache safety semantics where applicable
  - structured logging redaction
- Mavio backend SDK endpoints and models now owned by the iOS package:
  - `MavioAuthApi`
  - `MavioUserApi`
  - `MavioVerificationApi`
  - `MavioCorePath`
  - `JwtDetail`
  - `AuthPayload`
  - `EmailPasswordPayload`
  - `EmailRegisterPayload`
  - `AppleAuthPayload`
  - `UpdateProfilePayload`
  - `ChangeEmailPayload`
  - `BindEmailPayload`
  - `ChangePasswordPayload`
  - `RequestCodePayload`
  - `CodePurpose`
  - `SessionView`
  - `UserView`
  - `CreditChangeView`

### `:mavio-app-networking`

Packages:

- `com.mavio.app.networking`
- `com.mavio.app.requests`
- `com.mavio.app.domain`

Responsibilities:

- App glue:
  - `MavioApiClient`
  - `AppAuthSessionCoordinator`
  - `AppDeviceInfoProvider`
  - `AppNetworkEnvironmentProvider`
  - `AppNetworkLogger`
- Business endpoint factories still app-side in iOS:
  - GCS upload range endpoint
  - Gemini direct init
  - Gemini forwarded init
  - Gemini direct data/file upload
  - upload URL validators
- Placeholder session/domain state:
  - `UserCore`
  - `Token`
  - `User`

## Kotlin API Shape

The core API should be idiomatic Kotlin while preserving iOS semantics:

```kotlin
class NetworkClient(
    val environment: NetworkEnvironment,
    val authSession: AuthSessionRefreshing?,
    val deviceInfo: DeviceInfoProvider,
    val logger: NetworkLogger = NoopNetworkLogger,
    val json: Json = defaultJson,
    transport: NetworkTransport = OkHttpNetworkTransport(...)
) {
    suspend fun <T> send(
        endpoint: Endpoint<T>,
        progress: ((Double) -> Unit)? = null
    ): T

    suspend fun refreshTokenIfNeeded(): String
}
```

`Endpoint<T>` is immutable:

```kotlin
data class Endpoint<T>(
    val destination: NetworkDestination,
    val method: HttpMethod = HttpMethod.GET,
    val headers: Map<String, String> = emptyMap(),
    val queryItems: List<QueryItem> = emptyList(),
    val task: NetworkTask = NetworkTask.Plain,
    val acceptableStatusCodes: AcceptableStatusCodes = AcceptableStatusCodes.Success,
    val responseDecoder: ResponseDecoder<T>,
    val responseBodyLimit: ResponseBodyLimit = ResponseBodyLimit.Default,
    val cachePolicy: EndpointCachePolicy = EndpointCachePolicy.SessionDefault,
    val replayPolicy: EndpointReplayPolicy = EndpointReplayPolicy.Automatic
)
```

`NetworkDestination` is a sealed class:

```kotlin
sealed class NetworkDestination {
    data class Mavio(val path: MavioPath, val auth: MavioAuthPolicy) : NetworkDestination()
    data class External(val destination: ExternalDestination) : NetworkDestination()
}
```

`ResponseDecoder<T>` is an interface or `fun interface` with built-in JSON, raw data, empty, and custom variants:

```kotlin
fun interface ResponseDecoder<T> {
    suspend fun decode(response: HttpResponseMetadata, body: ByteArray): T
}
```

JSON uses `kotlinx.serialization`. The serialization dependency should be kept behind decoder helpers and models rather than scattered through caller code.

## Request Preparation And Header Contract

Android must follow the latest iOS Mavio backend header contract.

`DeviceInfoProvider` exposes:

```kotlin
interface DeviceInfoProvider {
    val appCode: String
    val appVersion: String
    val appPlatform: String
    val appPlatformVersion: String
}
```

Mavio-owned requests inject:

- `X-App-Code`
- `X-App-Version`
- `X-App-Platform`
- `X-App-Platform-Version`
- `X-App-Time`

The old iOS design headers are retired and must not be accepted from endpoint callers on Mavio requests:

- `X-Client-Time`
- `X-App-Id`
- `X-OS-Name`
- `X-OS-Version`
- `X-Device-Model`

Mavio destination caller-provided headers exclude:

- `Authorization`
- `Proxy-Authorization`
- `Cookie`
- `Set-Cookie`
- `Host`
- `Forwarded`
- `X-Forwarded-For`
- `X-Forwarded-Host`
- `X-Forwarded-Proto`
- any `X-Forwarded-*`
- `Cache-Control`
- `Pragma`
- current Mavio managed headers
- retired Mavio client headers

External destination caller-provided headers exclude:

- `Authorization`
- `Proxy-Authorization`
- `Cookie`
- `Set-Cookie`
- `Host`
- `Forwarded`
- `X-Forwarded-For`
- `X-Forwarded-Host`
- `X-Forwarded-Proto`
- any `X-Forwarded-*`
- `Cache-Control`
- `Pragma`

Header names must satisfy the same token-character rules as iOS. Header values containing control characters must be rejected or dropped consistently with iOS.

Sensitive cache bypass and logging sensitivity include:

- `authorization`
- `proxy-authorization`
- `cookie`
- `set-cookie`
- `x-api-key`
- `api-key`
- `x-goog-api-key`

Protocol-level headers are intentionally not tightened beyond current iOS behavior in this port.

## Pipeline Semantics

`NetworkClient.send(endpoint)` follows this flow:

1. For `.mavio(auth = refreshable)`, attempt proactive token refresh when the token is missing or nearly expired.
2. Prepare the request.
3. Send through internal transport.
4. For transient transport errors, use `TransportRetryPolicy` only when endpoint replay rules allow it.
5. For unacceptable HTTP status, classify failure.
6. For refreshable 401, run auth refresh and replay when endpoint replay rules allow it.
7. Keep auth replay attempt count separate from transport retry attempt count.
8. After auth replay, reset `transportAttempt` to `1`.
9. Enforce response body limits.
10. Decode response.
11. Preserve cancellation without wrapping it as a network failure.

HTTP 429, HTTP 503, and `Retry-After` do not trigger automatic retry by default.

JSON decoder empty-body behavior remains strict. Endpoints expecting empty responses must use the empty decoder.

## OkHttp Transport

`OkHttpNetworkTransport` is internal to `:mavio-network`.

Responsibilities:

- Build OkHttp `Request` from `PreparedRequest`.
- Execute calls through a `Call.Factory`.
- Stream response bodies instead of reading all bytes at once.
- Enforce response body limits while reading decompressed bytes.
- Retain bounded diagnostic response bodies.
- Convert IO/OkHttp errors into `NetworkError.RequestFailed`.
- Propagate coroutine cancellation and cancel the active OkHttp call.
- Support upload data and upload file tasks.
- Report upload progress as monotonic `Double` values in `0.0..1.0`.

The public API must not expose direct raw request execution. Tests must verify ordinary consumers cannot bypass the endpoint pipeline.

## Security Semantics

`ExternalDestination.https(url)`:

- requires `https`
- rejects user info
- rejects passwords
- rejects fragments
- rejects empty hosts
- rejects unsafe host text
- rejects percent-encoded authority boundary pollution
- rejects unsafe literal hosts:
  - localhost
  - private/local/special-use IPv4
  - suspicious non-standard IPv4 numeric forms
  - IPv6 loopback/unspecified
  - IPv6 link-local
  - IPv6 ULA
  - IPv6 multicast
  - documentation ranges
  - NAT64 well-known and local-use translation prefixes
  - Teredo
  - 6to4
  - IPv4-mapped and compatible IPv6 when the embedded IPv4 is unsafe

This validation does not resolve DNS and does not claim DNS rebinding protection.

Product-owned external endpoints must prefer `https(url, allowedHosts)` with exact host pinning. GCS and Gemini endpoints must use allowed host validation.

Path safety must reject raw dot segments, percent-decoded traversal, double-encoded traversal, encoded slash/backslash, raw backslash separators, and malformed percent encodings that could hide traversal.

## Logging Semantics

`NetworkLogger` receives structured observation events only.

Logs must not include:

- bearer token values
- API key values
- cookie values
- request or response bodies
- raw query strings
- raw full paths

URL observations include only:

- scheme
- host
- port
- path segment count
- query item count
- fragment presence

Request logging may indicate that sensitive headers exist, but must not log values.

## Auth Session And App Glue

`AppAuthSessionCoordinator` mirrors the iOS app glue with Kotlin coroutines:

- implements `AuthSessionRefreshing`
- implements access context provider interfaces
- wraps core `CoordinatedAuthSession`
- reads current token from `UserCore`
- treats `expiresAt == null` as nearly expired
- stages refreshed sessions before commit
- commits only the staged refresh result selected by the coordinator
- caps staged sessions at 8
- clears session and triggers login hook on refresh failure

`MavioApiClient`:

- owns a shared long-lived `NetworkClient`
- owns a shared long-lived transport/client owner
- builds a refresh client using the same transport
- avoids recursive refresh by using `MavioAuthApi.refreshSession()` with `.noRefresh`
- avoids strong retain cycles between coordinator, refresh client, and current-token auth session

`UserCore`, `Token`, and `User` are placeholders, matching the current iOS green host. They must be easy to replace with the real Android app session model later.

## App-Side Endpoint Semantics

### GCS

GCS check upload range:

- external destination
- allowed host: `storage.googleapis.com`
- method: `PUT`
- headers:
  - `Content-Length: 0`
  - `Content-Range: bytes */<size>`
- task: empty upload data
- accepts iOS current `2xx + 308` behavior
- decoder:
  - `200` or `201`: complete
  - `308` with empty body and no `Range`: none persisted
  - `308` with empty body and valid `Range`: incomplete
  - malformed range/body/status: invalid response

### Gemini

Gemini upload host: `generativelanguage.googleapis.com`

Direct init:

- external destination
- includes `x-goog-api-key`
- uses resumable upload start headers
- sends JSON body with display name
- extracts `x-goog-upload-url` case-insensitively from response headers
- validates returned upload URL host

Forwarded init:

- Mavio destination
- no external API key
- uses the same upload init request body and header contract

Direct file upload:

- external destination
- validates upload URL host and path safety
- supports data and file upload
- sends:
  - `Content-Length`
  - `X-Goog-Upload-Offset: 0`
  - `X-Goog-Upload-Command: upload, finalize`
- file upload computes size and sets expected file size, matching iOS behavior

## Mavio Backend SDK Endpoint Semantics

`MavioAuthApi`:

- `signIn(AuthPayload)` -> `POST /sessions`, auth `.none`, JSON `JwtDetail`
- `listSessions()` -> `GET /sessions`, auth `.refreshable`, JSON `[SessionView]`
- `signOut()` -> `DELETE /sessions/current`, auth `.refreshable`, empty decoder
- `refreshSession()` -> `POST /sessions/current/refresh`, auth `.noRefresh`, JSON `JwtDetail`
- `revokeSession(id)` -> `DELETE /sessions/{id}`, auth `.refreshable`, empty decoder

`MavioUserApi`:

- `me()` -> `GET /users/me`, auth `.refreshable`
- `updateProfile(username)` -> `PATCH /users/me`, auth `.refreshable`
- `deleteAccount()` -> `DELETE /users/me`, auth `.refreshable`, empty decoder
- `listCredits()` -> `GET /users/me/credits`, auth `.refreshable`
- `changeEmail(email, code)` -> `PUT /users/me/email`, auth `.refreshable`
- `bindEmail(email, passwordHash, code)` -> `POST /users/me/email/bind`, auth `.refreshable`
- `changePassword(oldPasswordHash, newPasswordHash)` -> `PUT /users/me/password`, auth `.refreshable`, empty decoder

`MavioVerificationApi`:

- `requestCode(email, purpose)` -> `POST /verifications`, auth `.none`, empty decoder

All Mavio backend SDK endpoints use `cachePolicy = noStore`.

JSON payloads and response models must preserve current snake_case and external enum variant names:

- `EmailPassword`
- `EmailRegister`
- `Apple`
- `password_hash`
- `identity_token`
- `token_type`
- `expires_at`
- `device_label`
- `created_at`
- `last_seen_at`
- `apple_linked`
- `has_password`
- `credit_balance`
- `balance_after`

## Test Strategy

The Android tests should be contract tests derived from the current iOS test behavior.

Required test groups:

- Gradle/module smoke tests
- public API surface tests
- endpoint model tests
- Mavio backend SDK endpoint tests
- JSON payload and response model tests
- path safety tests
- external destination literal-host SSRF tests
- request preparation/header filtering tests
- logging redaction tests
- body limit tests
- upload data/file progress tests
- transport retry tests
- auth refresh single-flight tests
- 401 replay tests
- app wiring tests
- GCS endpoint tests
- Gemini endpoint tests

The test command for completion is:

```bash
./gradlew test
```

## Implementation Phases

### Phase 0: Gradle project and test baseline

Create the independent Gradle project, modules, dependencies, and first smoke tests.

### Phase 1: Core models and Mavio backend SDK endpoints

Implement endpoint models, errors, decoders, request bodies, Mavio paths, and Mavio backend API factories.

### Phase 2: Request preparation and security boundaries

Implement URL/query/path safety, SSRF literal-host filtering, latest `X-App-*` header contract, managed/retired/ambient header filtering, cache markers, and logging redaction.

### Phase 3: OkHttp transport, body limit, and upload

Implement real transport, streaming response body collection, body limits, diagnostic retained bodies, upload data/file bodies, progress reporting, and cancellation mapping.

### Phase 4: Pipeline, retry, and auth replay

Implement proactive refresh, token refresh single-flight, 401 replay, retry budget separation, transient transport retry, cancellation semantics, and NET-1/R3 contract tests.

### Phase 5: App glue, GCS, and Gemini

Implement `MavioApiClient`, `AppAuthSessionCoordinator`, placeholder `UserCore`, GCS endpoint factories, Gemini endpoint factories, and app wiring tests.

### Phase 6: Final hardening review

Run all tests, compare Android contracts against iOS behavior, audit public API surface, and perform a strict multi-agent review before considering the port complete.

## Acceptance Criteria

- `./gradlew test` passes in `/Users/leoqin/Developer/Mavio/mavio_android`.
- `:mavio-network` has no Android framework dependency.
- Production callers cannot access raw request transport APIs.
- Mavio backend SDK endpoint contract matches current iOS.
- GCS/Gemini endpoint contract matches current iOS.
- Latest `X-App-*` Mavio header contract is implemented.
- Retired Mavio client headers are filtered on Mavio requests.
- Sensitive header values, tokens, bodies, raw query strings, and raw full paths are not logged.
- External destination literal-host SSRF filtering matches current iOS coverage.
- Auth refresh single-flight, 401 replay, and transport retry budget behavior match current iOS.
- Android does not unilaterally change NET-1, R3, or protocol-level header policy.
