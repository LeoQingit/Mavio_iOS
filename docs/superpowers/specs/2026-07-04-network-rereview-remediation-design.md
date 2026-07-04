# Network Rereview Remediation Design

## Context

The 2026-07-04 multi-agent rereview found no Critical runtime defects and no High runtime defects. The highest risks are clean-checkout delivery boundaries: submodule gitlinks, staged/unstaged splits, fixture mirror state, and Gradle lock/config splits. Runtime and privacy findings are Medium severity and can be fixed without expanding the public API.

URL, host, path, and baseURL input validation is explicitly out of scope. This design only covers runtime behavior, output privacy, parity, and delivery reproducibility.

## Chosen Approach

Use the approved Option A:

- Fix deterministic AFK defects first.
- Avoid new public API unless a defect cannot be fixed internally.
- Preserve the current replay/retry model and shared contract fixture strategy.
- Defer public API parity questions to HITL issues instead of forcing design migrations into this remediation.
- Finish by making the staged submission boundary reproducible from a clean checkout.

## Scope

### Immediate fixes

1. Redact real backend base URL output from parent shell scripts and invalid URL diagnostics.
2. Stop iOS tests from printing raw `NetworkError` enum payloads in failure messages.
3. Enforce iOS backend error summary scan limits for both direct `Data` failures and URLSession delegate collection.
4. Preserve iOS upload-session delegate behavior for long-timeout upload sessions.
5. Stop Android `NetworkClient.close()` from implicitly closing borrowed or injected auth sessions.
6. Fix submission boundaries so staged changes, fixture mirrors, Gradle locks, and submodule gitlinks can be reproduced by CI.

### Deferred HITL/API items

1. Whether Android should expose a public `NetworkError.diagnosticSummary` equivalent to iOS.
2. Whether iOS auth sessions need a public close/drain lifecycle.
3. Whether iOS `PreparedRequest` should replace `URLProtocol` request properties with explicit status policy fields.
4. Whether real-backend tests should become scheduled/protected-branch gates.

## Design Details

### Output Privacy

Shell script parent-process output must not print raw backend URLs. Scripts may print `present (redacted)` or a non-sensitive sentinel. Test and smoke-tool invalid URL diagnostics should report only that a base URL was present and invalid.

Tests should not interpolate `NetworkError` directly because Swift enum default descriptions can include associated `BackendError` values. Failure helpers should use a sanitized category or `diagnosticSummary`.

### iOS Backend Summary Scan Bounds

`NetworkError.fromHTTPFailure(statusCode:data:)` should never pass more than `maxBackendSummaryScanBytes` into summary decoding. Delegate collection should only feed scanner bytes up to the remaining scan budget, regardless of chunk size. The scanner can remain simple; the collector/direct decode call sites own the byte budget.

### iOS Upload Delegate Preservation

Upload timeout profiles create a temporary URLSession. The temporary session must retain the parent session's effective URLSession delegate behavior, including explicit delegates wrapped by safe redirect handling. The implementation should reuse the existing delegate router/base delegate where possible and keep the safe redirect delegate in the chain.

### Android Auth Ownership

Injected auth sessions are borrowed by default. Closing `NetworkClient` should close owned transport resources, but must not close arbitrary injected `AuthSessionRefreshing` instances just because they implement `AutoCloseable`. If future constructors need owned auth, add explicit ownership rather than implicit type-based ownership.

### Delivery Boundary

The final state must be reproducible by CI:

- iOS and Android network submodules are committed before parent gitlinks are staged.
- iOS canonical fixtures and Android mirrored fixtures/manifests describe the same content.
- Validator scripts and the scripts they validate are staged together.
- Gradle wrapper, plugin versions, lockfiles, and compatibility flags are staged together.

## Testing Strategy

Use TDD for behavior changes:

- Write failing privacy assertions before modifying scripts or diagnostics.
- Write oversized backend-summary tests before changing scan code.
- Write upload delegate inheritance tests before changing session factory behavior.
- Write Android shared auth-session close tests before changing `NetworkClient.close()`.

After implementation, run targeted iOS and Android unit tests, fixture mirror validation, CI config validation, wrapper validation, and staged diff checks.

## Non-Goals

- Do not add URL/host/path/baseURL input validation.
- Do not redesign public auth close/drain APIs.
- Do not broaden retry/replay public API.
- Do not make real-backend HITL/device tests mandatory in this remediation.
