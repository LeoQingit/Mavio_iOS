# Network Managed Session API Design

## Goal

Close the remaining low/medium API and documentation gaps after the network hardening pass by making the public session ownership model explicit and hard to misuse.

## Decisions

Use the stricter managed-session API direction:

- Public production callers should create URLSession-backed networking through `ManagedURLSession`.
- `URLSessionNetworkSession(urlSession:)` should no longer be a public API. It may remain internal for package tests and adapters that intentionally do not own session lifecycle.
- App-level custom sessions should expose the same explicit delegate opt-in available in the package layer, so Proxyman or custom trust handling can be wired without relying on hidden debug flags.
- `NetworkEnvironment.isDebug` remains public compatibility metadata for now, but must be documented as not affecting TLS, proxy trust, cookies, redirects, or session construction.
- `MavioPath.dynamic(_:)` accepts unencoded path strings. Literal percent characters are treated as path text and encoded during request construction, not as already-encoded escape sequences.

## API Shape

`URLSessionNetworkSession` keeps:

```swift
public init(managedSession: ManagedURLSession)
```

The raw URLSession initializer becomes internal:

```swift
init(urlSession: URLSession)
```

This preserves package-level tests using `@testable import MavioNetwork` while removing the public lifecycle footgun.

`MavioAPIClient` adds an overload:

```swift
public static func createCustomSession(
    configuration: SessionConfiguration = .default,
    delegate: URLSessionDelegate?,
    delegateQueue: OperationQueue? = nil
) -> ManagedURLSession
```

The existing `createCustomSession(configuration:)` remains for simple callers.

## Behavioral Requirements

1. Public API tests must fail if `URLSessionNetworkSession` exposes a public raw `URLSession` initializer.
2. Existing URLSession integration tests can continue using the raw initializer internally under `@testable`.
3. App wiring must allow an explicit delegate and delegate queue to reach `URLSessionNetworkSession.makeCustomSession`.
4. Cookie behavior is unchanged: presets default to `.disabled`, and `.shared` remains an explicit opt-in.
5. Redirect behavior is unchanged: default managed sessions reject cross-origin redirects, same-origin redirects pass, explicit redirect delegates remain honored.
6. `MavioPath` tests must show the public contract for literal percent input.

## Non-Goals

- Do not delete `NetworkEnvironment.isDebug`; it is public API and may be consumed outside this workspace.
- Do not add automatic Proxyman/debug trust wiring.
- Do not change external signed URL handling.
- Do not change cookie defaults.

## Test Strategy

- Add or tighten API surface tests in `NetworkPipelineTests`.
- Add App wiring test coverage in `NetworkWiringTests` for delegate/delegateQueue passthrough.
- Add a path preparation test demonstrating literal percent encoding for Mavio paths.
- Run `swift test --package-path Packages/MavioNetwork`.
- Run `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'`.

## Self-Review

- No placeholder requirements.
- Scope is limited to API surface, docs, and tests around already-hardened behavior.
- The selected approach is intentionally breaking for public direct raw URLSession construction, matching the user's preference for stricter green engineering standards.
