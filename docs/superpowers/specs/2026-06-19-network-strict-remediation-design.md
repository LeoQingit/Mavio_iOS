> **Superseded 2026-06-19:** Use `docs/superpowers/specs/2026-06-19-network-p2-p3-final-remediation-design.md` as the active design. This strict-remediation pass is retained only for audit history.

# MavioNetwork Strict Remediation Design

## Status

Approved by user direction on 2026-06-19: accept breaking API changes and remove historical compatibility baggage under the green host strategy.

## Goal

Close every P1-P3 finding from the strict review pass while keeping the framework small, explicit, and hard to misuse.

## Principles

- Prefer compile-time failure over compatibility shims when an old API can bypass a safety invariant.
- Keep production paths explicit: custom sessions are owned, external URLs are validated, and Mavio headers are framework-controlled.
- Preserve TDD for behavior changes. Every P1/P2 behavior change needs a failing XCTest before implementation.
- Historical design docs may remain as history only when clearly marked archived or superseded.

## Design

### Session Ownership

`URLSessionNetworkSession()` must no longer default to `URLSession.shared`, and its ignored `isDebugMode` initializer parameter is removed. Raw session injection remains explicit as `init(urlSession:)` for tests and truly borrowed sessions. Production wiring uses `ManagedURLSession` through `init(managedSession:)`, which retains the owner. `ManagedURLSession` invalidates in `deinit` as a final safety net.

### Cancellation

`NetworkClient.send` and the private execution pipeline add cooperative cancellation checks at the start and after every awaited phase that can otherwise return normally: proactive refresh, request preparation, session perform, refresh flight, retry entry, and decode. Custom decoder cancellation is preserved instead of being wrapped as `.decodingFailed`. Progress callbacks queued onto caller-provided queues use a request-scoped relay so queued blocks do not run after cancellation/completion.

### Error Retention And Diagnostics

`RetainedResponseBody` always caps to `NetworkError.maxRetainedBodyBytes`; public arbitrary cap construction is removed. Backend error decoding retains full `detail` only for bodies within the raw retention limit. Oversized backend envelopes decode bounded code/message metadata with `detail == nil`. `localizedDescription` no longer exposes server-controlled `backend.msg`; callers can inspect `BackendError.msg` deliberately. Diagnostics emit retained and original body byte counts.

### Request Safety

Mavio requests drop a broader framework-owned header denylist: `Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`, `Host`, `Forwarded`, `X-Forwarded-For`, `X-Forwarded-Host`, and `X-Forwarded-Proto`. `NetworkEnvironment` rejects polluted base URLs with user info, query, or fragment.

`NetworkDestination.external` no longer accepts raw `URL`. It carries an `ExternalDestination` value created by validated factories. Generic external destinations must be HTTPS and must not contain user info or fragments. GCS and Gemini upload validators restrict to exact known hosts.

### App Wiring And Docs

`MavioAPIClient.shared` must be testable through an internal factory seam so production wiring can assert the managed session, providers, logger, and environment are present. Current reconnect docs name `MavioAPIClient.send`, not legacy `NetworkCore.send`. Superseded issue/spec docs are marked archived or superseded so future agents do not revive old APIs.

## Verification

- `swift test --package-path Packages/MavioNetwork`
- `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests`
- Removed/stale symbol scans over active sources and current docs.
- Final multi-agent spec and P0/P1/P2 code-quality review.
