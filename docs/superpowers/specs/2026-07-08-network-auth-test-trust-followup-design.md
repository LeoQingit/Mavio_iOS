# Network Auth and Test Trust Follow-up Design

## Scope

This pass fixes the source-controlled findings from the latest multi-agent review:

- iOS terminal refresh-failure clearing must not clear a newer session without marking login-required.
- Android terminal refresh-failure clearing must expose an atomic "clear and require login" state transition, matching the iOS app-level semantics.
- iOS token refresh waiters cancelled after commit starts must release their own continuations without cancelling the underlying commit.
- iOS real-backend XCTest proof must use structured `xcresult` data, not log grep.
- Android OkHttp response collection must close the response if ownership is not transferred to the collector.
- Android terminal 401 cleanup failures must not replace the original `Unauthorized` error.
- Android network CI validator must reject sibling iOS checkouts whose `HEAD` differs from `.github/network-ci/ios-ref.txt`.

This pass intentionally does not change URL, host, path, baseURL, or upload-port defenses. It also does not add a hard cap to Gemini memory-backed uploads; the accepted policy remains "documented small-payload API, prefer file-backed overload for large payloads."

## Design

### Auth invalidation state

Terminal refresh failure should produce one observable state transition: the affected session is cleared and login-required becomes true. Clearing token/user and later marking login-required creates a transient inconsistent state and can lose invalidation when generations overlap.

iOS should make `UserCore` expose a generation-checked clear-and-require-login operation. `AppAuthSessionCoordinator` should call that operation during terminal refresh-failure clearing and use its returned generation for notification. Android should expose the same operation on `UserSessionStore`/`UserCore` and use it from `AppAuthSessionCoordinator`.

Manual logout remains different: it clears the session and leaves login-required false unless the UI flow explicitly requests login.

### Token refresh waiter cancellation

Once a refresh flight begins commit, waiter cancellation must not cancel the commit. It should still remove and resume that waiter with `CancellationError`, so cancelled callers do not retain continuations until a slow commit completes.

### Real-backend proof

`run-real-backend-tests.sh` should pass `-resultBundlePath` to `xcodebuild test`, parse the resulting `.xcresult`, and require the exact lifecycle XCTest identifier to be present with a passed status. Log redaction remains only for human output; it is not test-execution proof.

### Android transport ownership

`OkHttpNetworkTransport.onResponse` should treat response ownership as explicit. If launching or registering the collection job throws before ownership is transferred, the catch path must close the response. If the collector claims ownership, the existing collector completion path owns closure.

### Android terminal 401 error preservation

When terminal 401 handling triggers auth cleanup, the API caller should still observe the original `NetworkError.Unauthorized`. Cleanup or invalidation handler failures should be attached as suppressed/logged side effects where possible, not replace the request failure.

### Android local pin validator

When a sibling iOS checkout exists, Android's network CI validator should require its `HEAD` to equal `.github/network-ci/ios-ref.txt`. Missing sibling checkout may warn/skip as before; mismatched sibling checkout must fail closed because local fixture loading can otherwise validate against the wrong checkout.

## Testing

Use vertical TDD slices:

- Add focused iOS tests for overlapping terminal invalidation and waiter cancellation.
- Add Android tests for atomic login-required clearing, OkHttp response closure on setup failure, terminal 401 error preservation, and sibling pin mismatch.
- Add shell-level tests for structured real-backend result validation using small fixture files where possible.
- Re-run the targeted test suites and validators after each slice.

## Deferred

- Android branch protection and immutable required-check trust remain human-owned GitHub settings work.
- Gemini memory-backed upload hard cap remains deferred by explicit decision.
- URL/host/path/baseURL/upload-port defense parity remains deferred by explicit scope.
