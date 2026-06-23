# Network Review Remediation B Design

## Goal

Fix the newly reviewed MavioNetwork issues without expanding the public API unnecessarily or weakening the safety defaults established in prior hardening rounds.

## Scope

This batch fixes seven reviewed findings:

1. Sensitive/authenticated requests must not read stale URLCache entries.
2. External destination host validation must reject percent-encoded authority boundary characters.
3. App refresh staging must not use a single shared slot that can be overwritten by a cancelled or late refresh.
4. `.noRefresh` must not silently send an unauthenticated request when the auth session cannot provide a current token.
5. Public `AuthSessionRefreshing` fallback errors must not bypass refresh-failure notification.
6. Upload progress cancellation must not race with final `1.0` emission.
7. Tests must cover the fixed behavior and remove directly conflicting source-shape assertions.

Follow-up-only items are explicitly out of scope for this batch:

- Make strict concurrency warnings-as-errors a default SwiftPM/Xcode/CI setting.
- Add a full simulator-running app facade test for default `MavioAPIClient.send`.
- Convert every remaining source-shape test to behavior tests.
- Change the user's existing decision to keep broad external-host acceptance for now.
- Change the existing decisions not to add a default `Accept` header or default `304` success handling.

## Design Decisions

### 1. Sensitive Cache Reads

`EndpointRequestPreparer` will treat these requests as cache-bypassing:

- `endpoint.cachePolicy == .noStore`
- Mavio destinations with `auth != .none`
- Requests containing `Authorization`, `Proxy-Authorization`, `Cookie`, `x-api-key`, `api-key`, or `x-goog-api-key`

For those requests it will set:

```swift
request.cachePolicy = .reloadIgnoringLocalCacheData
```

It will keep the existing `URLSessionNetworkSession.nonCacheableRequestPropertyKey`. The cache policy prevents stale reads; the URLProtocol property prevents writes through `willCacheResponse`.

### 2. External Host Canonicalization

`ExternalDestination.https(_:)` will validate both decoded and percent-encoded host forms.

The validator will reject hosts containing:

- control characters, including NUL
- whitespace
- `/`
- `\`
- `@`
- `?`
- `#`
- empty decoded or encoded host

The validator will also reject percent-encoded forms that decode to authority boundary characters, such as `%00`, `%2f`, `%5c`, `%40`, `%3f`, and `%23`.

Percent-encoded ordinary host characters remain allowed if the decoded host is safe. For example, `%31%32%37.0.0.1` decodes to `127.0.0.1`, then the existing unsafe IP check rejects it.

### 3. App Refresh Staging

`AppAuthSessionCoordinator` will replace:

```swift
private var mostRecentLoadedSession: (refreshID: UInt64, token: Token)?
```

with:

```swift
private var stagedLoadedSessions: [UInt64: Token] = [:]
```

`loadRefreshedSession()` will:

1. Check cancellation before calling the loader.
2. Await `refreshTokenLoader()`.
3. Check cancellation again before mutating actor state.
4. Allocate a new `refreshID`.
5. Store `stagedLoadedSessions[refreshID] = token`.
6. Return `AuthSessionRefreshResult(accessToken: token.token, refreshID: refreshID)`.

`commitRefreshedSession(_:)` will:

1. Check cancellation.
2. Require `result.refreshID`.
3. Remove exactly `stagedLoadedSessions[refreshID]`.
4. Throw `AppAuthSessionCoordinatorError.staleRefreshCommit` if no matching staged token exists.
5. Commit the removed token to `UserCore`.

This prevents a late cancelled loader from overwriting a newer staged refresh.

### 4. `.noRefresh` Without Current-Token Support

The public API will not restore `AuthTokenRefreshPolicy.currentOnly`. Restoring that public enum case would reintroduce source-compatibility risk for external exhaustive switches.

Instead, `.noRefresh` will require the auth session to support `AuthSessionCurrentAccessTokenProviding` through the existing SPI path. If a `.noRefresh` endpoint has an auth session that cannot provide a current token, the request will fail with `NetworkError.invalidRequest(reason:)` before preparing or sending the request.

It must not silently use an empty token or send an unauthenticated request.

### 5. Public Auth Fallback Error Handling

`AuthRetryHandler` will keep the current `CoordinatedAuthSession` / SPI gate behavior.

For a plain public `AuthSessionRefreshing` fallback:

- Cancellation errors remain cancellation.
- `NetworkError.unauthorized` from proactive `.reuseIfValid` will notify refresh failure with no gate and throw the unauthorized error.
- Non-`NetworkError` refresh-stage failures will notify refresh failure with no gate and throw the original error.
- Other `NetworkError` refresh-stage failures will throw the original error instead of continuing with a bare request.
- 401 force-refresh fallback failures will apply `shouldNotifyRefreshFailure(for:)`; failures that return `true` will call `handleRefreshFailureIfNeeded(for: nil)`, and all non-cancellation failures will resolve to terminal unauthorized rather than retrying or sending another request.

The important invariant is that a refresh failure must not downgrade into a protected request sent without a valid token.

### 6. Upload Progress Cancellation

`UploadProgressReporter` will own cancellation state on its serial callback queue.

It will add:

```swift
private var isCancelled = false
func finishIfActive()
```

`cancel()` will set `isCancelled = true` and clear the handler on the callback queue.

`finishIfActive()` will emit `1.0` only if cancellation has not already been observed on the same queue. Regular progress reports may continue to use the existing monotonic behavior while the handler exists.

`URLSessionNetworkSession.collectedUpload(...)` will call `reporter?.finishIfActive()` instead of `reporter?.finish()` after the post-transport cancellation check.

### 7. Tests

This batch will add behavior tests for:

- `.downloadOptimized` with a preloaded URLCache: sensitive requests must bypass the cached response and hit the URLProtocol path.
- External hosts with `%00`, `%2f`, `%5c`, `%40`, `%3f`, `%23`, whitespace, and decoded unsafe IP forms.
- App refresh staging with two staged refresh IDs committing independently and stale commit rejected.
- `.noRefresh` with a non-SPI public auth session failing before sending.
- Public auth fallback proactive and force-refresh unauthorized failures notifying refresh failure.
- Upload cancellation before final progress preventing `1.0`.

Directly conflicting source-shape assertions, such as requiring `reporter.finish()` after `Task.checkCancellation()`, will be removed or rewritten as behavior tests. API surface guard tests remain when they protect intentional public/SPI boundaries.

## Verification

The implementation must pass:

```bash
git diff --check
git -C Packages/MavioNetwork diff --check
swift test --package-path Packages/MavioNetwork
swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors
swift build --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing
```
