# Network P2 Remediation Design

## Goal

Fix all P2 findings from the network framework review without widening the public API more than necessary. The changes harden cancellation, refresh failure handling, progress callback lifetime, app refresh wiring, URL path validation, redirect behavior, and production diagnostics.

## Scope

This pass covers only P2 findings:

- Refresh failure notification must not be lost after the one-shot gate is marked.
- Cancelled callers must not start token refresh work after awaited token state reads.
- Queued upload progress callbacks must not run after request completion or failure.
- App-side token refresh must use the same dependency graph as the client being constructed.
- Path safety must reject recursively encoded dot segments and encoded separators.
- Managed URL sessions must use a safe default redirect policy.
- Failure logs must include safe diagnostics, and URL logging must avoid raw query values.

P3 findings remain out of scope for this implementation.

## Design

### Refresh and Cancellation

`NetworkClient.refreshTokenIfNeeded()` and proactive refresh split async token state reads into explicit local values. After each await that can return normally, the pipeline checks `Task.checkCancellation()` before starting refresh work. `TokenRefreshCoordinator.refreshFlight` also checks cancellation before joining or starting a flight so direct package use remains safe.

`notifyRefreshFailureIfNeeded` keeps cancellation checks before the report gate. Once a caller wins the gate, `provider.onRefreshFailed()` is always awaited. This preserves the one-shot semantics while preventing a cancelled request from consuming the only notification slot.

### Progress Lifetime

`NetworkClient.send` owns the request-scoped `NetworkProgressRelay` for the entire send call and releases it in a `defer` that runs on success, failure, and cancellation. Queued progress blocks still capture the relay, but after completion `emitIfActive` observes cancellation and drops the callback without invoking the user closure.

### App Refresh Wiring

`MavioAPIClient.Dependencies` builds the refresh transport and the app token provider from the same resolved dependencies. The default `AppTokenProvider` no longer hard-wires the global `MavioAPIClient.shared`; callers that use custom dependencies get refresh requests through the matching environment, logger, and managed session.

### URL Safety and Redirects

`PathSafety` performs bounded recursive percent-decoding. At each layer it rejects ambiguous separators and raw or decoded `.` / `..` segments. Invalid percent encodings remain acceptable only if the current layer is otherwise safe, matching the existing tolerant behavior.

`URLSessionNetworkSession.makeCustomSession` installs a default redirect delegate when no delegate is provided. The default policy rejects cross-origin redirects and allows same-origin redirects. Explicit delegates remain supported for callers that need a custom policy.

### Diagnostics and Privacy

`NetworkLogEvent` gains an optional `diagnosticSummary` field. Network failures populate it from safe `NetworkError.diagnosticSummary` data: category, status, backend code, retained body byte count, original body byte count, and truncation state. Raw body, backend message, and detail are never logged.

URL redaction stops logging query values by default. It preserves query item names so developers can still see route shape without leaking user data. Known upload path token redaction remains in place.

`AppNetworkLogger` emits selected safe fields as public OSLog interpolation and keeps URL/message/private diagnostic detail private.

## Testing Strategy

Each P2 fix is implemented with a red-green test:

- Cancellation during token state read with nearly-expired token does not call refresh.
- Pre-cancelled coordinator refresh does not call provider.
- Refresh failure notification still calls `onRefreshFailed()` after the gate is marked.
- Queued progress after success and after failure does not invoke the handler and releases captures.
- A custom `MavioAPIClient.Dependencies` refresh uses the custom session/environment rather than global shared.
- Double-encoded dot segment paths are rejected for Mavio paths, external destinations, and upload validators.
- Cross-origin redirects are rejected by the default managed session.
- Failure logs include safe diagnostics and redacted URLs do not include raw query values.

The verification commands are:

```bash
swift test --package-path Packages/MavioNetwork
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5'
```

## Notes

This workspace is not a git repository, so the design and implementation cannot be committed from this session.
