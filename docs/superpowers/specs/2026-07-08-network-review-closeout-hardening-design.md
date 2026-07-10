# Network Review Closeout Hardening Design

## Scope

This batch fixes the latest multi-agent review findings that can cause production auth lockups, missing logout transitions, or CI trust false-greens.

In scope:

1. Android CI must reject unexpected root checkout steps, clear JVM option environment consistently, and avoid claiming a fully isolated Gradle probe while trusting repo-external caches.
2. Android `TokenRefreshCoordinator.closeAndDrain()` must not deadlock when a flight already being drained reenters `closeAndDrain()` from commit/discard.
3. iOS and Android production auth invalidation must expose a consumed app/session state, not only set an internal flag.
4. Android Gemini file-backed direct upload must not pay replay snapshot cost when the endpoint disables transport retry and cannot use that snapshot.
5. Android upload replay snapshot cleanup must not delete active snapshots only because their mtime is older than a fixed cutoff.
6. Runtime parity and source-audit tests must observe production settings instead of self-asserting fixture text.

Out of scope:

- URL, host, path, and baseURL input-defense changes.
- Gemini memory-backed upload hard caps.
- A heavy auth refresh state-machine rewrite.

## Design

### CI Trust Boundary

Android workflow validation will treat checkout steps as a closed set. The unit job may have exactly the root repository checkout and the canonical iOS fixture checkout. Any additional checkout into `.` or missing `path` is rejected. Shell hardening will unset `JAVA_OPTS`, `JDK_JAVA_OPTIONS`, and `_JAVA_OPTIONS` wherever Gradle is invoked through a hardened path. The Gradle probe will either use a clean isolated home or clearly keep cache reuse out of the trusted assertion.

iOS workflow validation will treat Perl as an inline interpreter capable of writing persistent environment files, matching the existing Ruby/Python/Node checks.

### Auth Close/Drain

`closeAndDrain()` will detect when the current coroutine is running inside a `CurrentFlightContext`. If global close is already in progress and the current flight is the one being drained, the reentrant call must not wait on `closeCompletion`. It should request task cancellation for the current flight, let commit/discard finish, and allow the outer drain to complete.

`NonCancellable` will be narrowed where feasible. Cleanup and state finalization remain non-cancellable; waiting on arbitrary user-provided commit/discard work should not create an unbounded caller-cancellation black hole.

### Auth Invalidation Consumption

iOS will add the missing `AppSessionViewState` binding expected by tests and wire `ContentView` to show a login-required state when `UserCore` publishes or durably stores `loginRequired=true`.

Android app networking will expose production invalidation through the existing `sessionInvalidationHandler` hook instead of relying on a no-op default. If no real UI shell exists in this module, tests will at least prove `MavioAPIClient` wires the handler and that `UserCore.loginRequired()` is not the only observable endpoint.

### Upload Replay

Gemini file-backed direct upload will default to non-replay-safe unless a retry path can use replay. This preserves the file-backed large upload API without a 2 GiB replay snapshot precondition.

Snapshot cleanup will be active-safe. A snapshot directory may be deleted only when it is both framework-owned and not active. If a durable active marker/lease is not available, cleanup should become conservative enough to avoid deleting any directory that could belong to an in-flight request.

### Test Quality

Runtime connectivity fixture tests will add a production-facing assertion for Android `retryOnConnectionFailure=false`. Source-audit tests will ban real wall-clock `withTimeout(` from close stress tests except where explicitly justified by a narrow allowlist.

## Testing

- Android shell validator tests for forbidden extra checkout and JVM env unsets.
- Android auth coordinator tests for external-close-first plus reentrant `closeAndDrain()` from commit/discard.
- iOS `NetworkWiringTests` for durable and notification-driven login-required UI state.
- Android app networking tests for production invalidation handler wiring.
- Android Gemini endpoint tests proving file-backed upload does not create a replay snapshot.
- Android snapshot cleanup tests proving active old snapshots survive and stale inactive snapshots are cleaned.
- Android runtime contract test observing production OkHttp retry-on-connection setting.
- iOS validator self-test for Perl persistent env mutation.

## Acceptance Criteria

- No P1 finding from this batch remains unaddressed except a deliberately documented HITL UI decision.
- Focused iOS and Android tests pass, or any environment-only failure is explicitly identified.
- No changes are made to deferred URL/host/path/baseURL input-defense behavior.
