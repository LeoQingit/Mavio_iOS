# iOS NetworkClient Owned Session Lifecycle Design

> Implemented on 2026-06-29. Retained as design history; current runtime truth is `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`, `NetworkClient+EndpointPipeline.swift`, and `docs/superpowers/issues/2026-06-29-ios-networkclient-owned-session-lifecycle-deferred.md`.

Date: 2026-06-29
Status: Approved for implementation planning

## Context

Fourth-round network review item C8 found that iOS `NetworkClient` can create and retain a custom `ManagedURLSession`, but the public client API cannot express deterministic ownership or invalidation. Today the convenience initializer creates a managed session and relies on `ManagedURLSession.deinit` as the primary cleanup path. That prevents callers from explicitly releasing resources at a service boundary and leaves the model weaker than Android, where lifecycle ownership is represented by a closeable owner.

This design only covers client-level session ownership. Upload endpoint timeout sessions remain local to `EndpointPipeline` and continue to use their existing `defer { finishTasksAndInvalidate() }` cleanup path.

## Goals

- Add an explicit, deterministic close API for `NetworkClient`.
- Preserve the value-type `NetworkClient` public shape while making close state shared across copies.
- Avoid over-closing externally supplied shared sessions by default.
- Keep the API small and compatible with current call sites.
- Fail fast before auth/session work when a closed client is used.
- Keep `ManagedURLSession.deinit` as a fallback leak guard, not the primary lifecycle contract.

## Non-Goals

- Do not redesign endpoint upload session cleanup.
- Do not add URL, host, path, or base URL input defense changes.
- Do not align iOS and Android connectivity timeout semantics in this change.
- Do not expose lifecycle controls through app-level `MavioAPIClient.shared`.
- Do not introduce a broader public `NetworkSessionOwner` abstraction.

## Public API

Add:

```swift
public enum NetworkClientSessionOwnership: Sendable {
    case owned
    case borrowed
}
```

Add:

```swift
public func close()
```

`close()` is synchronous, non-throwing, and idempotent.

Initializer behavior:

- `NetworkClient(... sessionConfiguration:)` creates a `ManagedURLSession` and marks it `.owned`.
- `NetworkClient(... managedSession:, sessionOwnership: .borrowed)` defaults to `.borrowed`.
- Callers may pass `sessionOwnership: .owned` when they intentionally transfer close responsibility to the client.
- Internal test injection with `networkSession` remains non-owning.

The preferred public managed-session initializer shape is:

```swift
public init(
    environment: NetworkEnvironment,
    authSession: (any AuthSessionRefreshing)?,
    deviceInfo: any DeviceInfoProviding,
    logger: any NetworkLogging = NoopNetworkLogger(),
    jsonEncoderFactory: JSONEncoderFactory = .default,
    managedSession sessionOwner: ManagedURLSession,
    sessionOwnership: NetworkClientSessionOwnership = .borrowed
)
```

## Runtime Semantics

`NetworkClient` remains a `struct`, but stores a private shared lifecycle reference. Copies of a client share that lifecycle. If any copy calls `close()`, every copy is considered closed.

`close()` performs an atomic transition from open to closed. Only the first caller performs side effects. Later calls return without changing behavior.

When the lifecycle owns a session, `close()` calls `ManagedURLSession.invalidateAndCancel()`. This immediately cancels in-flight URLSession tasks and prevents resource retention. When the lifecycle borrows a session, `close()` marks the client closed but does not invalidate the supplied session.

In-flight requests that are already inside URLSession may complete through existing cancellation or request failure paths. The close operation does not rewrite those in-flight errors to `invalidRequest`.

`ManagedURLSession.deinit` remains as a fallback cleanup guard. It must remain idempotent with explicit client close.

## Closed Client Errors

All public send entry points check the lifecycle before touching auth, request preparation, or transport. A new request against a closed client throws:

```swift
NetworkError.invalidRequest(reason: "Network client is closed.")
```

This is intentionally not `CancellationError` and not `NetworkError.requestFailed`. It represents invalid use of a closed client, not a caller-initiated task cancellation or a transport failure.

## App-Layer Guidance

`MavioAPIClient.shared` remains long-lived and does not expose a public close surface. App wiring that creates one shared `ManagedURLSession` for main and refresh clients should continue to avoid accidental cross-client over-close. If app-level teardown is ever needed, it should be designed separately at the app service boundary.

## Test Plan

Implementation must be test-driven. Add failing tests before implementation for:

- An owned convenience-created client closes its managed session exactly once.
- Repeated `close()` calls are idempotent.
- A borrowed `managedSession` client marks itself closed but does not invalidate the external session.
- A `managedSession` client with explicit `.owned` invalidates that session on close.
- Closing one copied `NetworkClient` closes the shared lifecycle for all copies.
- A closed client fails fast before touching `NetworkSession`.
- A closed client fails fast before touching `AuthSessionRefreshing`.
- Concurrent `close()` calls perform one invalidation and do not deadlock.
- An in-flight request on an owned URLSession-backed client is cancelled when `close()` is called.

Regression tests should reuse existing recording or blocking session helpers where possible, and add only narrowly scoped test doubles when the existing helpers cannot observe the required behavior.

## Implementation Notes

- Use a private lifecycle box with lock-protected state rather than mutating value fields on `NetworkClient`.
- Keep `sessionOwner` available for existing internal tests and wiring assertions, but do not let direct access bypass lifecycle ownership semantics.
- `ensureOpen()` should be called at the public send boundary so closed clients fail before auth refresh or transport access.
- Per-upload sessions created for upload timeout profiles stay independent from the client lifecycle and continue to be invalidated by `EndpointPipeline`.
