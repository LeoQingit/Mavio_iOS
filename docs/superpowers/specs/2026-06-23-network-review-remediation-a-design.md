# Network Review Remediation A Design

## Goal

Fix the latest multi-agent review findings that affect API boundaries, network correctness, diagnostics, and test safety nets before performing the larger endpoint pipeline object-model refactor.

This spec is phase A. Phase B is intentionally separate and will redesign the full endpoint pipeline object graph after phase A is implemented and verified.

## Review Inputs

The latest review covered:

- `Packages/MavioNetwork/Sources/MavioNetwork`
- `Packages/MavioNetwork/Tests/MavioNetworkTests`
- `Mavio/Networking`
- `Mavio/Requests`
- `MavioTests/NetworkWiringTests.swift`

Findings to handle in phase A:

- P1: production app code imports `@_spi(AuthSessionRefreshLoading)` and depends on package refresh internals.
- P2: retained response body metadata can under-report original bytes for truncated exempt responses.
- P2: Gemini/GCS upload request factories trust caller-provided size values.
- P2: ordinary public API exposes arbitrary custom `NetworkSession` injection.
- P2/P3: response body limit propagation and public API shape need behavior/compile safety nets.
- P3: small lifecycle, error classification, visibility, and documentation/API cleanup items.

## Non-Goals

Phase A will not perform the full `NetworkClient+EndpointPipeline.swift` object-model refactor. That work belongs to phase B and will be designed after phase A is green.

Phase A will not add DNS-resolution-level SSRF protection. It will document the existing literal-host protection and add/strengthen host allowlist APIs for the app's known external upload domains.

Phase A will not introduce client-side HTTP `429`/`503` `Retry-After` behavior. The current conservative transport-retry policy remains unchanged.

## Design

### 1. Public Auth Coordinator Instead of App SPI

`MavioNetwork` will expose a stable public auth coordinator that owns single-flight refresh, refresh reuse fallback, staged load/commit, and refresh failure notification semantics.

The app will provide business-specific closures:

- get the current token string
- check whether the current token is nearly expired
- load a refreshed session without committing it
- commit a refreshed session
- handle refresh failure

`AppAuthSessionCoordinator` will stop importing `@_spi(AuthSessionRefreshLoading)` and will no longer reference `TokenRefreshFlightError` or `refreshFlight`. The package-owned coordinator will translate internal refresh failures into `AuthSessionAccessToken` behavior while preserving the existing `reuseIfValid` fallback semantics.

The app-level coordinator may remain as a thin wiring adapter, but it must depend only on public `MavioNetwork` API.

### 2. Accurate Retained Body Metadata

The URLSession collection path will carry body metadata internally instead of collapsing everything to `Data`.

The internal representation will include:

- retained body data, capped at `NetworkError.maxRetainedBodyBytes`
- observed byte count
- truncation flag derived from observed bytes versus retained bytes

`RetainedResponseBody` will gain an internal initializer that accepts retained data and original byte count. Public `NetworkError` cases remain unchanged.

This fixes diagnostics for exempt or terminal responses where the collector retains only 256 KiB but observes more bytes. The diagnostic summary must report the observed original byte count and `bodyTruncated=true`.

### 3. Upload Size Correctness

Gemini direct file upload will stop trusting a caller-provided file size.

`GeminiUploadEndpoints.directFileUpload(uploadURL:fileURL:fileSize:)` will be replaced by a throwing `directFileUpload(uploadURL:fileURL:)` that reads the file size from file attributes and uses that value for `Content-Length`.

Gemini init endpoints and GCS upload range checks will validate size inputs before constructing headers:

- size must be non-negative
- invalid size throws `NetworkError.invalidRequest`
- missing local file throws `NetworkError.fileNotFound`

The `Data` upload overload continues to derive `Content-Length` from `Data.count`.

### 4. Custom Transport API Boundary

Ordinary public consumers should not inject arbitrary `NetworkSession` conformers into `NetworkClient`.

Production public API remains:

- `NetworkClient(... sessionConfiguration:)`
- `NetworkClient(... managedSession:)`
- `URLSessionNetworkSession.makeCustomSession(...)`
- `URLSessionNetworkSession(managedSession:)`

The arbitrary `networkSession:` initializer and `NetworkSession` protocol will be moved out of the ordinary public surface. They may remain available internally or via a testing SPI if app/package tests need stubs.

This keeps redirect safety, cache/cookie isolation, response body limits, and upload semantics under package-controlled transport paths for production users.

### 5. Test Safety Nets

Phase A will add behavior and compile-contract tests before phase B refactors the pipeline.

Required tests:

- `NetworkClient.send` with real `URLSessionNetworkSession(managedSession:)` enforces endpoint body limits during transport for data responses.
- Upload paths pass endpoint `responseBodyLimit` into transport.
- Stub network sessions record the `responseBodyLimit` they receive for data, upload data, and upload file flows.
- An external compile probe verifies ordinary public consumers can use managed production paths.
- An external compile probe verifies ordinary public consumers cannot implement/inject custom `NetworkSession` or call legacy `data(for:)` / `upload(for:body:progress:)` convenience APIs.

Existing source-scan tests may remain temporarily, but critical API and behavior guarantees must no longer rely only on regex/string scans.

### 6. P3 Cleanup

Phase A will also handle low-risk cleanup:

- Add or strengthen host allowlist construction for external destinations used by Gemini/GCS upload URLs.
- Document that generic external destination host checks reject unsafe literal hosts but are not DNS rebinding protection.
- Mark disk cache and shared cookie configuration as unsafe or document the risk clearly while preserving safe defaults.
- Use weak capture for queued `NetworkProgressRelay` callback delivery.
- Align direct refresh-flight cancellation semantics with the public refresh path.
- Throw `NetworkError.fileNotFound` for missing upload files.
- Reduce app-local networking wiring visibility from `public` to `internal` except for APIs intentionally used outside the module.
- Delete the empty `Packages/MavioNetwork/Sources/MavioNetwork/MavioNetwork.swift` file if package layout and tests still compile without it.

## Phase B Boundary

Phase B will redesign `NetworkClient+EndpointPipeline.swift` as complete pipeline objects. It will cover:

- auth retry and refresh replay ownership
- transport retry ownership
- logging and diagnostics ownership
- failure classification ownership
- response body policy ownership

Phase B will begin only after phase A passes package tests, app build-for-testing, and final code review.

## Verification

Phase A is complete only when:

- `swift test --package-path Packages/MavioNetwork` passes.
- `xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing` passes.
- App code has no production `@_spi(AuthSessionRefreshLoading)` import.
- Ordinary public API compile probes prove custom transport injection is not public.
- Final multi-agent review reports no P0/P1/P2 findings introduced by phase A.
