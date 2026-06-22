# Network Production Hardening Design

## Goal

Harden the Mavio network framework against production security, privacy, replay, cancellation, and auth coordination failures, accepting public API breaking changes where needed to close unsafe paths instead of preserving compatibility wrappers.

## Scope

This design covers:

- `Packages/MavioNetwork/Sources/MavioNetwork`
- `Mavio/Networking`
- `Mavio/Requests`
- `Packages/MavioNetwork/Tests`
- `MavioTests`

It does not introduce background upload support, a general retry/backoff engine, or app-level user messaging for network errors.

## Decisions

### 1. URLSession security defaults

All package-created sessions must be isolated from process-wide credential state by default.

`URLSessionNetworkSession.makeCustomSession(...)` will set:

- `urlCredentialStorage = nil`
- cookie storage according to existing `CookiePolicy`, still defaulting to `.disabled`
- cache behavior according to `SessionConfiguration`

Delegate injection is no longer a general production escape hatch. Public app APIs must not expose arbitrary `URLSessionDelegate` creation for release network clients. If debug proxy support remains, it must be DEBUG-only and explicit. A custom delegate must not be able to weaken the default same-origin redirect protection; redirect decisions must pass through the safe same-origin guard even when an explicit delegate participates.

### 2. External destination trust boundary

Generic external destinations must be policy-bound.

The existing HTTPS-only validation is not enough for production trust boundaries because backend/config/user-provided URLs can still point at localhost, private IPs, link-local hosts, or unintended public hosts. The hardened model keeps typed external factories for known upload providers and restricts arbitrary external URLs by default.

Required behavior:

- GCS upload endpoints accept only `storage.googleapis.com` upload paths.
- Gemini upload endpoints accept only `generativelanguage.googleapis.com` upload paths.
- Generic external destinations reject localhost, loopback, private IPv4 ranges, IPv6 loopback/link-local/unique-local forms, user info, fragments, non-HTTPS schemes, and traversal-unsafe paths.
- If future arbitrary public HTTPS destinations are needed, they must pass through an explicit host policy object or factory name that makes the trust decision visible at the call site.

### 3. 401 refresh retry replay policy

`MavioAuthPolicy.refreshable` currently means both "this request may trigger token refresh" and "this request may be replayed after refresh." Those concerns must be separated.

Endpoints need an explicit replay policy:

- Default: automatic 401 retry is allowed only for replay-safe requests.
- Mutable requests with bodies or uploads must not be replayed unless the endpoint explicitly opts in.
- Uploads and POST/PUT/PATCH mutations must require either an explicit replay-safe policy or an idempotency key policy before retrying.
- If a 401 cannot be retried due to replay policy, the framework should surface `.unauthorized` with bounded diagnostics and should not call the session twice.

This makes duplicate creates, payments, mutations, and uploads a conscious endpoint decision.

### 4. Refresh single-flight and stale commit correctness

Multiple clients sharing the same auth session must not silently bypass single-flight refresh. The app facade already uses a long-lived shared client; the hardened model must make the invariant testable and harder to violate.

Required behavior:

- The app shared facade continues to use one long-lived `NetworkClient`.
- Tests lock that `MavioAPIClient.send` delegates through the shared client path, not a fresh client per call.
- If multiple clients intentionally share an auth session, they must share a `TokenRefreshCoordinator` and `TokenRefreshScope`.
- `AppAuthSessionCoordinator.commitRefreshedSession(_:)` must not silently succeed for stale `refreshID`. A stale commit should throw an explicit error so the refresh flight does not return an uncommitted access token.

### 5. Proactive refresh terminal failures

Proactive refresh failures must be classified.

Transient failures can still fall back to sending with the current access token. Terminal refresh failures, such as backend unauthorized/revoked auth responses, must call `handleRefreshFailure()` once and fail before sending stale credentials.

This prevents a revoked refresh session from being masked by a still-valid access token until a later request happens to fail.

### 6. Response body privacy

Raw response body retention in `NetworkError` must be treated as sensitive.

The hardened default should not expose raw retained bytes to arbitrary consumers. The framework may retain bounded internal metadata for diagnostics, but public errors should prefer:

- status code
- backend `code` and bounded `msg`
- retained/original byte counts
- truncation flag

If callers need raw failure body bytes, they must use an explicit opt-in API. Existing app logging must continue to avoid raw URL, query, header values, and body data.

### 7. Cancellation and progress correctness

Cancellation must win over late success signals where observable UI state could be wrong.

Required behavior:

- `URLSessionNetworkSession.upload(... progress:)` checks cancellation before emitting final `1.0`.
- `TokenRefreshCoordinator.refresh(using:scope:)` checks cancellation before returning a success result from the public API.
- Existing NetworkClient paths keep their post-await cancellation checks.
- Queued progress callbacks must not retain or invoke user handlers after cancellation, success, or failure.

### 8. Device info provider isolation

App device headers should not read UIKit values from arbitrary executors during request preparation.

`AppDeviceInfoProvider` should become an immutable provider whose UIKit-derived values are captured at app/client construction time. If the capture needs UIKit main-thread access, it should happen on `MainActor` before the provider is injected.

## Testing Strategy

Tests should follow vertical TDD slices through public or package-level interfaces.

Required tests:

- Default session configuration has `urlCredentialStorage == nil`.
- Custom session configuration maps all timeout/connectivity/TLS/cache/cookie fields.
- Production/public app API no longer exposes arbitrary delegate injection.
- Explicit delegates cannot bypass same-origin redirect protection.
- Generic external destination rejects localhost/private/link-local/reserved IP targets.
- GCS and Gemini typed upload validators continue accepting valid provider URLs and rejecting polluted URLs.
- Mutable refreshable endpoints do not replay 401 by default.
- Explicit replay-safe mutable endpoints do replay exactly once and use the refreshed token.
- Stale refresh commit throws and does not return an uncommitted token to retry.
- Terminal proactive refresh unauthorized calls `handleRefreshFailure()` and does not send the protected request.
- Transient proactive refresh failure still falls back to the current token.
- Public coordinator refresh observes cancellation after commit success.
- Upload progress does not emit final `1.0` after cancellation wins.
- App network logger keeps diagnostic and message privacy marked `.private`.
- App facade shared-client invariant is locked by a source probe or behavior test.

## Migration Notes

Expected breaking changes:

- Public delegate-based custom session creation may be removed or made DEBUG/internal.
- Generic external destination construction may require an explicit trust policy or typed factory.
- Endpoints that currently rely on automatic POST/upload 401 replay must declare replay safety or supply idempotency metadata.
- Consumers relying on raw `NetworkError` body bytes must move to an explicit opt-in diagnostic API.
- App device provider construction may become async/MainActor-aware or require precomputed static values.

## Open Risks

Some provider-specific upload URLs may use host variants not covered by the current exact-host validators. Those should be added as typed allowlist cases only after confirming provider documentation and threat model.

The replay policy cannot prove server-side idempotency. It only prevents accidental replay by default and makes opt-in visible at endpoint definition time.
