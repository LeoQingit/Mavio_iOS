# Network Raw URLSession Entry Removal Design

## Goal

Remove the internal `URLSessionNetworkSession(urlSession:)` entry point by migrating its remaining tests to the managed-session path, so the network framework has one URLSession ownership model for normal data requests.

## Decision

Adopt the narrow cleanup:

- Delete `URLSessionNetworkSession.init(urlSession: URLSession)`.
- Migrate the six direct test call sites in `EndpointAuthPolicyTests` to `URLSessionNetworkSession.makeCustomSession { configuration.protocolClasses = [...] }` plus `URLSessionNetworkSession(managedSession:)`.
- Keep `ManagedURLSession(urlSession:)` internal for lifecycle-focused tests.
- Keep `collectRawSessionDataResponse` for now because it is still reachable through internal managed-session lifecycle tests that intentionally construct a `ManagedURLSession` without a delegate router.

This is an architecture收口, not a transport rewrite. The change removes a misleading session injection seam without changing production request behavior.

## Rationale

Production construction already uses `ManagedURLSession` through `URLSessionNetworkSession(managedSession:)`. The raw initializer is only used by package tests to attach custom `URLProtocol` classes. Those tests can express the same intent through `makeCustomSession`, which is closer to the production path and includes the delegate router, response body collector, redirect delegate, cache policy, and invalidation ownership.

Deleting only this initializer improves the API shape without expanding the work into unrelated fallback removal. Removing `collectRawSessionDataResponse` in the same pass would require a separate review of internal lifecycle tests and no-delegateRouter behavior.

## Behavioral Requirements

1. No Swift source or docs should reference `URLSessionNetworkSession(urlSession:)` after the migration, except historical superseded docs if intentionally left untouched.
2. The auth refresh retry tests must still verify real `URLSession` behavior with `URLProtocol` stubs.
3. The retried request must still replay body data for replay-safe POST endpoints.
4. Terminal unauthorized responses must still enforce configured response body limits.
5. Diagnostic truncation behavior must remain covered for both managed-session and raw/no-delegateRouter helper variants where those tests already exist.
6. Production API and app wiring must not change.

## Non-Goals

- Do not remove `ManagedURLSession(urlSession:)`.
- Do not remove `collectRawSessionDataResponse`.
- Do not redesign `NetworkSession`, `CollectedHTTPBodyNetworkSession`, or the response body limit collector.
- Do not change redirect, cookie, cache, TLS, auth, or retry semantics.
- Do not modify app-level `MavioAPIClient` construction.

## Implementation Shape

Replace each test pattern:

```swift
let configuration = URLSessionConfiguration.ephemeral
configuration.protocolClasses = [RealRefreshRetryURLProtocol.self]
let urlSession = URLSession(configuration: configuration)
defer { urlSession.invalidateAndCancel() }
...
networkSession: URLSessionNetworkSession(urlSession: urlSession)
```

with:

```swift
let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
    configuration.protocolClasses = [RealRefreshRetryURLProtocol.self]
}
...
networkSession: URLSessionNetworkSession(managedSession: managedSession)
```

The managed session owns invalidation, so explicit `defer { urlSession.invalidateAndCancel() }` is no longer needed at those call sites.

## Test Strategy

- Run `swift test --package-path Packages/MavioNetwork`.
- If the full package test suite is slow or environment-blocked, first run the focused MavioNetwork tests that contain the migrated call sites, then report the broader verification status clearly.
- Search with `rg "URLSessionNetworkSession\\(urlSession:"` after the edit and require zero live Swift call sites.

## Risk Assessment

Risk is low because the affected initializer is not a production path. The main regression risk is that tests may begin exercising the delegate-router collector instead of the raw `URLSession.bytes` fallback. That is desirable for these auth retry tests because it brings them closer to production behavior. The raw fallback remains covered separately by existing helper variants until a dedicated cleanup decides whether it should disappear.

## Self-Review

- No placeholders remain.
- Scope is limited to one constructor and the tests that depend on it.
- The design avoids the larger fallback-removal refactor.
- Requirements preserve current production behavior and existing auth retry semantics.
