# Network Review Remediation Batch 11 Design

## Non-goals

- Do not redesign auth refresh state machines.
- Do not add Gemini memory-backed upload caps.
- Do not change URL, host, path, or baseURL input-defense policy.
- Do not change the two explicit auth replay decisions captured in the issue.

## Design

### Android manual refresh cleanup

`NetworkClient.refreshTokenIfNeeded()` already gives fatal and cancellation errors priority. Preserve that rule, but for ordinary cleanup failures from `handleRefreshFailureIfNeeded(...)`, attach the cleanup exception to the original refresh/auth failure with `addSuppressed(...)` and throw the original failure.

This matches the 401 replay path and keeps diagnostics without hiding the actual cause.

### Login-required idempotency

`UserCore.clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration(...)` should be a no-op when the target generation is already `token == nil && user == nil && loginRequired == true`. Returning `nil` prevents callers from emitting a second external invalidation callback.

This is deliberately store-level and non-breaking. It does not attempt to cancel an arbitrary already-running external handler; handlers should continue to treat the callback as a notification and derive UI from durable login-required state.

### Android testing client API

Move `MavioAPIClient.makeTestingClient(...)` from public package API to `internal`. Keep internal tests using it. Update source-shape tests and docs to assert it is not supported public API.

### iOS NetworkClient lifecycle

Change `NetworkClient` from `public struct` to `public final class`. Its internals already share lifecycle through `NetworkClientLifecycle`; class semantics make that ownership model explicit and remove misleading copy semantics.

### iOS ProxymanDelegate

Keep the type under `#if DEBUG`, but make it internal. DEBUG trust opt-in remains possible from inside `MavioNetwork`; production and external package API no longer expose it.

### Fixture mirror pin

Do not update Android `.github/network-ci/ios-ref.txt` until the iOS repo has a commit containing the fixture manifest changes. Keep this as a sequencing item.
