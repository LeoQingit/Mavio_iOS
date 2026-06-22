# Network P2/P3 Final Remediation Design

## Goal

Close every P2/P3 finding from the second strict review of MavioNetwork while preserving the green engineering direction: accept breaking API changes, remove historical compatibility baggage, and prefer simple enforceable invariants over opt-out documentation.

## Decisions

### URL Safety

`NetworkEnvironment` is the Mavio API trust root. It must reject polluted base URLs, including raw or percent-decoded `.` / `..` path segments, just as `MavioPath.dynamic` does. Valid base path prefixes such as `/v1` remain supported.

### Error Payloads And Diagnostics

Failure handling must not carry oversized response bodies across token-refresh suspension points. Mavio 401 handling converts raw `Data` into a small `UnauthorizedFailureBody` before any refresh await, and downstream retry/error construction only receives that bounded context. Diagnostic summaries may include backend `code`, but the value is sanitized, control characters are normalized, and output is length bounded.

### Session And Concurrency API

`SessionConfiguration` becomes an immutable `Sendable` value. Reusable presets contain only Sendable configuration data and no delegate/queue references. Per-session delegate wiring is passed through `makeCustomSession` parameters. `ProxymanDelegate.isDebugMode` is immutable. `ManagedURLSession` can only publicly own sessions it creates through the factory; tests may still use internal construction through `@testable`. `UploadOptions` becomes immutable.

### App Wiring

`MavioAPIClient.shared` construction gets an internal factory seam that lets tests assert the managed session owner, providers, logger, and environment are wired. The public facade `refreshTokenIfNeeded()` must be directly covered for refresh failure behavior: it throws without invoking refresh-failure logout/session clearing.

### Docs And Regression Scans

Historical specs, plans, and issues must start with a superseded banner. Active scan commands include `docs/superpowers/plans`. Public API regression checks should be strengthened beyond narrow regexes where practical in XCTest/source probes.

## Acceptance Criteria

- Raw and encoded dot segments in `NetworkEnvironment.baseURL.path` are rejected.
- Oversized Mavio 401 bodies are bounded before refresh awaits.
- `diagnosticSummary` does not emit raw multiline or unbounded backend codes.
- Strict concurrency probe passes with warnings as errors for the package.
- Public API no longer exposes unsafe `ManagedURLSession(urlSession:)` to package consumers.
- `UploadOptions` and `SessionConfiguration` public stored properties are immutable.
- App wiring tests cover the shared construction seam and facade refresh failure.
- Historical docs have line-1 superseded banners and scans include plans.
- `swift test --package-path Packages/MavioNetwork` passes.
