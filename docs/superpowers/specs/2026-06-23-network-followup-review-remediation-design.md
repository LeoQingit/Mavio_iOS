# Network Follow-up Review Remediation Design

## Goal

Close the follow-up findings from the latest multi-agent review of `Packages/MavioNetwork` and `Mavio/Networking` without widening public API surface or weakening the existing production hardening.

## Scope

This remediation covers the current parent repository commit `13ec4d9` and nested `Packages/MavioNetwork` commit `a557eca`.

The review found no P0 issues. The accepted scope is:

- Accept the breaking `NetworkSession` protocol signature change and lock the new conformer contract with compile probes.
- Prevent external authenticated requests from entering `URLCache`.
- Remove the raw upload fallback that cannot provide transport-time response body limiting.
- Fix the `TokenRefreshFlight.register` commit-point cancellation race.
- Ensure terminal refreshable `401` responses do not bypass endpoint `responseBodyLimit`.
- Delete the now-unused `uploadWithProgress` helper.
- Split `NetworkSession.swift` private implementation into focused files after behavior fixes pass.

Out of scope:

- Reintroducing source compatibility for old `NetworkSession` conformers.
- Changing the user-approved default policy that external HTTPS destinations may target arbitrary public domains.
- Adding certificate pinning, Accept header defaults, 304 default acceptance, or large-file download APIs.

## Decisions

### 1. NetworkSession Protocol Compatibility

The project accepts a one-time source-breaking change for `NetworkSession` conformers.

The protocol will keep the new required methods:

- `data(for:responseBodyLimit:)`
- `upload(for:body:responseBodyLimit:progress:)`

The old signatures will not be restored as protocol requirements. Instead, tests must compile an external consumer that implements the new signatures so future changes cannot silently break package consumers or test doubles.

### 2. Authenticated External Requests Are Non-cacheable

`PreparedRequest` will mark a request non-cacheable when either of these is true:

- The endpoint explicitly uses `.noStore`.
- The endpoint is an authenticated Mavio destination.
- The final request contains a sensitive identity header.

The sensitive header list is intentionally narrow:

- `Authorization`
- `Proxy-Authorization`
- `Cookie`
- `X-Api-Key`
- `Api-Key`

This keeps public, unauthenticated external requests cacheable when callers deliberately configure a cache, while preventing credential-bearing responses from entering `URLCache`.

### 3. Raw Upload Fallback Removal

The raw `URLSession.uploadTask(... completionHandler:)` path will be removed because it buffers the full response body before `responseBodyLimit` can be enforced.

`URLSessionNetworkSession` upload behavior must use the managed delegate collector path for transport-time response body limiting. Any internal raw upload fallback or helper that claims limit support without chunk-level collection will be deleted. Tests will verify managed upload still stops when response body limits are exceeded.

### 4. Commit-point Cancellation Invariant

`TokenRefreshFlight` has an invariant: once commit begins, waiter cancellation must not cancel the shared refresh task or prevent the refresh result from being committed.

`cancelWaiter` already protects this invariant. `register` must mirror it. If a continuation is registering while its task is already cancelled, and the flight has entered commit, `register` must keep that waiter attached to the flight and let the commit terminal result resolve it.

### 5. Terminal 401 Body-limit Semantics

Refreshable Mavio `401` responses may bypass endpoint `responseBodyLimit` only when the current attempt can still refresh and replay.

The exemption is allowed only when all are true:

- Destination is `.mavio(..., .refreshable)`.
- The endpoint allows replay after refresh.
- The request has not already retried after refresh.
- An auth session is available to perform refresh.

If a `401` is terminal because retry is unavailable, already attempted, or refresh fails and the original unauthorized response will be surfaced, the endpoint `responseBodyLimit` must be enforced before throwing.

### 6. Dead Code Removal

`uploadWithProgress` will be deleted. It is no longer part of the real upload path and would mislead future maintenance around upload response limiting.

### 7. NetworkSession File Split

After behavior fixes pass, split private implementation out of `NetworkSession.swift` without changing behavior or public API.

Target files:

- `NetworkSession.swift`: public protocol, `ManagedURLSession`, and `URLSessionNetworkSession` entry points.
- `URLSessionDelegateRouter.swift`: collector registration and URLSession delegate forwarding.
- `ResponseBodyLimitCollector.swift`: response collection, body limit enforcement, and continuation completion.
- `URLSessionSafetyDelegates.swift`: redirect, trust forwarding, and cache policy delegates.
- `UploadProgressReporter.swift`: upload progress relay, KVO state, and upload body size helpers.

The split must be mechanical and come after the functional fixes so any failures are easy to attribute.

## Testing Strategy

Use TDD for each behavior fix:

- Add a compile probe for an external `NetworkSession` conformer using the new required signatures.
- Add external authenticated cache tests showing sensitive headers trigger the non-cacheable marker and `willCacheResponse` rejects caching.
- Add or update upload response limit tests to prove managed upload still cancels on oversized responses after raw fallback removal.
- Add a `TokenRefreshCoordinator` race test for cancelled registration after commit begins.
- Add endpoint pipeline tests for:
  - first refreshable `401` can still refresh and replay even when body exceeds endpoint limit;
  - final `401` after retry enforces endpoint body limit;
  - no-auth-session `401` enforces endpoint body limit.
- Add a no-reference check for `uploadWithProgress`.
- Run full package and app integration verification:
  - `swift test --package-path Packages/MavioNetwork`
  - `xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing`

## Rollout

Implement in phases:

1. API contract and cache hardening.
2. Upload raw fallback deletion and upload tests.
3. Token refresh cancellation invariant.
4. Terminal `401` body-limit semantics.
5. Dead code cleanup and `NetworkSession.swift` file split.
6. Final multi-agent review and verification.

Each phase should be committed separately in the nested package when it changes package code, then the parent repository should update the package gitlink after all phases pass.
