# Network Strict Review Remediation Design

## Context

On 2026-06-23, five read-only review agents re-audited `Packages/MavioNetwork` and `Mavio/Networking` after the previous hardening batch. They found no P0 issues and no blocking cache/header/security regressions. The remaining work is focused on making response limits real production memory protection, tightening auth replay side effects, strengthening regression tests, and removing small maintenance noise.

## Confirmed Decisions

### 1. Response body limit must be enforced during transport

`ResponseBodyLimit` must become a real transport-time hard limit, not a post-read pipeline check. The `URLSessionNetworkSession` production path must stop accumulating bytes as soon as the endpoint limit is exceeded and surface `NetworkError.responseTooLarge(byteCount:limit:)`.

The implementation will cover both normal data requests and upload responses. The pipeline may keep a defensive post-`perform` check, but the primary OOM protection belongs in the session layer. Tests must use a URLSession-backed path with a custom URLProtocol or equivalent, not only a stub that returns a prebuilt `Data`.

### 2. Auth replay with an explicit token override skips proactive auth

When `execute` receives `authorizationTokenOverride`, that request attempt already has a specific token selected by the refresh path. It must skip `refreshTokenBestEffortIfNeeded` entirely for that attempt. This avoids an unused `.reuseIfValid` call whose result is later overwritten and prevents accidental second refresh attempts before a replay.

### 3. Refreshable Mavio 401 keeps auth semantics ahead of general body limit

For `.mavio(..., .refreshable)` responses with HTTP 401, refresh/retry classification has priority over the general response body limit. The unauthorized body must still be bounded by existing retained-body truncation, so a huge 401 body is never propagated in full through errors or logs.

For non-refreshable statuses and non-401 responses, `ResponseBodyLimit` remains the normal guard.

### 4. Replay 401 after a successful refresh reports failure once per refresh flight

If a shared refresh succeeds but several concurrent replayed requests still receive 401, the package must call `handleRefreshFailure()` only once for that refresh result. The package/auth boundary owns this once-only behavior; app code must not be required to paper over repeated notifications.

The endpoint pipeline must not regain direct dependency on `TokenRefreshFailureReportGate` or `TokenRefreshFlightContext`. Any new notification state should be exposed as a high-level auth retry/reporting context.

### 5. Critical external compile probes run by default

Key public API and SPI boundaries must be covered by a lightweight compile probe that runs under normal `swift test`, not only when `RUN_COMPILE_PROBES=1` is set.

The default probe must cover:

- external consumer construction of `Endpoint`
- external consumer visibility of `NetworkError.responseTooLarge`
- non-SPI consumers being unable to access SPI-only auth loading APIs

Slow or exhaustive probes may remain opt-in, but these boundary checks must be always-on.

### 6. Low-risk maintenance cleanup is included

Delete the app-layer empty files:

- `Mavio/Networking/NetworkCore.swift`
- `Mavio/Networking/NetworkTypeAliases.swift`

Keep `Packages/MavioNetwork/Sources/MavioNetwork/MavioNetwork.swift` for now as the package target marker.

Tighten `TokenRefreshFlight.task` access by taking task snapshots under the existing lock and cancelling outside the lock. This is a maintainability and Sendable-proofing change; it must not alter continuation resume ordering and must not introduce awaits or continuation resumes while holding the lock.

## Non-Goals

- No large download API will be added.
- No default HTTP 429/503 retry or `Retry-After` behavior will be added.
- No broad file split of `NetworkClient+EndpointPipeline.swift` or `NetworkSession.swift` is included in this remediation.
- No change to the decision that external endpoints may carry explicitly supplied external `Authorization` headers.

## Testing Requirements

The implementation must add focused tests for:

- URLSession-backed normal responses exceeding `ResponseBodyLimit` stop early and throw `responseTooLarge`
- URLSession-backed upload responses exceeding `ResponseBodyLimit` stop early and throw `responseTooLarge`
- refreshable Mavio 401 with a body larger than the default response limit still enters refresh/retry semantics with bounded retained body
- retry after refresh does not call `.reuseIfValid` when `authorizationTokenOverride` is present
- concurrent replay 401 after a shared successful refresh calls `handleRefreshFailure()` once
- default compile probe validates external public API and SPI boundaries
- `TokenRefreshFlight` tests remain green after task snapshot cleanup

Full verification must include:

- `swift test --package-path Packages/MavioNetwork`
- `xcodebuild build-for-testing -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator'`

If concrete simulator tests remain unavailable due local destination or signing constraints, report that limitation explicitly.
