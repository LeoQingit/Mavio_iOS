# Network Raw URLSession Entry Removal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove `URLSessionNetworkSession(urlSession:)` after migrating its remaining tests to the managed-session path.

**Architecture:** Production already constructs URLSession-backed transport through `ManagedURLSession`. This plan makes the auth retry integration tests use that same owner path, then deletes the raw initializer while leaving raw/no-delegateRouter fallback behavior untouched for existing lifecycle tests.

**Tech Stack:** Swift, XCTest, Swift Package Manager, MavioNetwork.

---

## File Structure

- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
  - Replace direct raw `URLSession` setup with `URLSessionNetworkSession.makeCustomSession { configuration.protocolClasses = [...] }`.
  - Inject `URLSessionNetworkSession(managedSession:)` at the six direct call sites.
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
  - Delete the internal `init(urlSession: URLSession)` initializer only.
  - Keep `ManagedURLSession(urlSession:)` and `collectRawSessionDataResponse`.

### Task 1: Migrate Direct Auth Retry Tests To Managed Session

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`

- [x] **Step 1: Confirm the current direct raw URLSession call sites**

Run:

```bash
rg -n "URLSessionNetworkSession\\(urlSession:" Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
```

Expected: six matches in `EndpointAuthPolicyTests.swift`.

- [x] **Step 2: Replace each raw URLSession setup**

Change this pattern:

```swift
let configuration = URLSessionConfiguration.ephemeral
configuration.protocolClasses = [RealRefreshRetryURLProtocol.self]
let urlSession = URLSession(configuration: configuration)
defer { urlSession.invalidateAndCancel() }
```

to:

```swift
let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
    configuration.protocolClasses = [RealRefreshRetryURLProtocol.self]
}
```

Change each corresponding client injection from:

```swift
networkSession: URLSessionNetworkSession(urlSession: urlSession)
```

to:

```swift
networkSession: URLSessionNetworkSession(managedSession: managedSession)
```

- [x] **Step 3: Run the focused auth policy tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter EndpointAuthPolicyTests
```

Expected: tests compile and the `EndpointAuthPolicyTests` suite passes.

### Task 2: Delete The Raw URLSessionNetworkSession Initializer

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`

- [x] **Step 1: Remove only the raw initializer**

Delete this initializer:

```swift
init(urlSession: URLSession) {
    self.urlSession = urlSession
    self.sessionOwner = nil
    self.delegateRouter = nil
}
```

Do not delete `public init(managedSession:)`, `ManagedURLSession(urlSession:)`, or `collectRawSessionDataResponse`.

- [x] **Step 2: Verify no live Swift references remain**

Run:

```bash
rg -n "URLSessionNetworkSession\\(urlSession:" Packages/MavioNetwork -g '*.swift'
```

Expected: no matches.

- [x] **Step 3: Run the package tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: package test suite passes.

### Task 3: Final Review And Reporting

**Files:**
- Review: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Review: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`

- [x] **Step 1: Check implementation diff**

Run:

```bash
git -C Packages/MavioNetwork diff -- Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift
```

Expected:
- `URLSessionNetworkSession.init(urlSession:)` is removed.
- The six auth retry call sites use `makeCustomSession` and `managedSession`.
- Existing `ManagedURLSession` lifecycle comments remain untouched.

- [x] **Step 2: Check root status**

Run:

```bash
git status --short
git -C Packages/MavioNetwork status --short
```

Expected: only the intended package source/test changes and this plan file are new or modified, plus any pre-existing package dirtiness already accounted for.

- [x] **Step 3: Report verification evidence**

Include:
- Focused auth test command and result.
- Full package test command and result.
- Reference search command and result.
- Note that `ManagedURLSession(urlSession:)` and `collectRawSessionDataResponse` were intentionally kept.

## Self-Review

- The plan covers every requirement in `docs/superpowers/specs/2026-06-24-network-raw-urlsession-entry-removal-design.md`.
- No placeholders remain.
- Type names and method signatures match the current source.
- Scope stays within one initializer and its direct test call sites.
