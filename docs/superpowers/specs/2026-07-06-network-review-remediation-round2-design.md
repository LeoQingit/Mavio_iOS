# Network Review Remediation Round 2 Design

## Goal

Fix the actionable findings from the latest multi-agent review without expanding the deferred URL/host/path/baseURL input-defense scope or mixing runtime fixes with policy-only backlog decisions.

## Scope

This round uses a three-layer remediation model.

### Layer 1: Runtime and parity fixes

These items affect production behavior, resource use, cancellation, diagnostics, or iOS/Android parity and should be implemented first.

- Add bounded, cancellable replay-safe upload-file snapshot behavior on both platforms.
- Move iOS replay-safe upload-file snapshot work off the caller executor so large uploads do not block UI-facing callers.
- Preserve correct Android OkHttp enqueue failure classification instead of converting synchronous setup failures into transport-close cancellation.
- Make iOS upload progress monotonic across retry/replay attempts, matching Android.
- Add iOS upload progress backpressure/coalescing so slow progress callbacks cannot build an unbounded queue.
- Improve Android decoding-failure diagnostics to match iOS-style safe summaries without logging raw body/debug text.
- Add a production-safe boundary for Android app-level network logging when a non-noop sink is injected.
- Make HITL/release-gate script mode fail closed when either entire platform is skipped.

### Layer 2: Test and documentation hardening

These items do not directly change runtime behavior, but they reduce future regression risk.

- Replace or supplement brittle source-string tests with behavior tests where the review found weak signal.
- Update stale pin documentation so it matches the actual CI pin files.
- Keep source audits only where no practical behavior test exists, and avoid self-audits that merely check test names.

### Layer 3: Backlog and policy decisions

These items are valid concerns but should not be hidden inside runtime code changes.

- GitHub branch protection and required checks must be enabled on the three remote `main` branches.
- `MavioNetworkAndroid` should get standalone CI if direct pushes or pull requests are allowed on that repository.
- Production SPKI/certificate pinning is a security policy decision and requires product/operations confirmation.
- Public API naming changes such as iOS `ExternalDestination.https(_:)` vs Android `trustedHttps(...)` require compatibility planning.
- Hard public limits for `uploadData` payload sizes require product/API semantics because existing callers may rely on current behavior.

## Design Principles

Runtime fixes must be narrow and observable. Each runtime change gets a red/green regression test before implementation, preferably through the existing public endpoint/client/session surface. Source-string assertions are acceptable only as a last resort for build/gate wiring that cannot be exercised locally.

Parity fixes must preserve the current shared-fixture model. If a behavior intentionally differs between platforms, the difference must be documented as intentional rather than silently drifting.

Resource-bound fixes must fail predictably. Upload snapshot limits should surface existing network error types where possible, clean up partial files, and avoid leaving unmarked temporary directories. Long-running file work should check cancellation at natural boundaries.

Logging and diagnostics must remain safe by construction. New diagnostics may include status, byte counts, truncation flags, category names, and error type names. They must not include raw response bodies, tokens, header values, full URLs with query strings, coding path values, or debug descriptions that may contain user data.

## Proposed Implementation Shape

### Upload snapshot bounds and offload

iOS should move `UploadFileReplaySnapshot.make` behind an async boundary inside `EndpointPipeline.send`. Snapshot work should run on a non-main execution context and call `Task.checkCancellation()` before and after expensive file operations. The snapshot path should enforce a maximum replay snapshot size and should verify marker creation before copying.

Android already uses an IO dispatcher for snapshot work. It should add the same snapshot size limit and marker-failure semantics so iOS and Android fail consistently for oversized replay-safe file uploads.

The limit should be internal configuration first, not new public API. If existing app code already has product upload limits, the internal snapshot limit should be at least as high as those app-level limits to avoid surprising valid uploads.

### Progress monotonicity and backpressure

iOS should add monotonic filtering to `NetworkProgressRelay`, matching Android's `MonotonicUploadProgress`. Values less than or equal to the last emitted non-terminal value are discarded. Final `1.0` remains terminal and is emitted once after successful response decoding.

For queued progress callbacks, iOS should coalesce pending non-terminal values per relay. A slow callback queue should receive the latest value rather than every intermediate event. This keeps memory bounded and prevents delegate callback pressure from growing without limit.

### Android enqueue failure classification

`OkHttpNetworkTransport.enqueueCallIfOpen` should distinguish transport close cancellation from ordinary enqueue/setup exceptions. Cleanup should unregister the call and cancel progress/body state without resuming the continuation with a synthetic close cancellation when a non-close exception is already being propagated.

Fatal `Error` cleanup should unregister the active call before rethrowing, without converting the fatal error into a retryable network failure.

### Diagnostics and logging

Android decoding failure events should include safe response metadata equivalent to iOS: category, status code, retained/original body byte counts when available, truncation flag, decoding error type, and a bounded coding-path-depth equivalent if available. The implementation should avoid raw body text and raw exception messages unless already classified safe.

Android app logging should make unsafe sinks opt-in for debug or should provide a structured privacy-aware logger wrapper. The default must remain no-op. Production injection of a plain string sink should not accidentally emit host/origin metadata to logcat or analytics without an explicit choice.

### HITL release gate

When `MAVIO_RELEASE_GATE=1`, `run-cross-platform-network-tests.sh` should reject `MAVIO_SKIP_IOS=1` and `MAVIO_SKIP_ANDROID=1`, in addition to the existing device-test skip rejection. Normal local smoke-test usage may still allow platform skips when release gate is not enabled.

## Testing Strategy

Use TDD, one vertical slice at a time.

- Upload snapshot limit: add iOS and Android tests for oversized replay-safe upload-file endpoints failing before upload and cleaning partial snapshot files.
- iOS snapshot offload: add a test hook proving snapshot work does not run on the caller's main actor/thread where feasible; otherwise test cancellability and document the offload mechanism.
- OkHttp enqueue classification: add tests for synchronous setup exception surfacing as request failure and fatal error unregistering active calls.
- Progress monotonicity: add iOS retry/replay upload progress tests matching existing Android expectations.
- Progress backpressure: add an iOS test with a controlled callback queue proving only bounded/latest non-terminal callbacks are retained.
- Android decoding diagnostics: add tests that decoding failures emit safe metadata and do not leak body/debug/coding-path text.
- Android app logger privacy: add tests for default no-op, debug/explicit sink behavior, and production-safe gating.
- HITL release gate: add shell validator or script tests for `MAVIO_RELEASE_GATE=1` plus platform skip variables.
- Test hardening: replace each identified brittle source-string test with behavior coverage or mark it as a deliberate source audit with a comment explaining why behavior coverage is not practical.

## Exclusions

This round does not implement URL/host/path/baseURL/upload URL input-defense parity changes. It also does not directly enable GitHub branch protection, because that is remote repository configuration. The design will create a clear checklist for the user or an authorized automation to apply those settings.

## Success Criteria

- All Layer 1 runtime findings are fixed or converted into explicit, documented backlog items with a reason.
- iOS and Android unit/package tests pass from clean command invocations.
- CI configuration validators pass.
- New tests fail against the reviewed behavior and pass after implementation.
- A final multi-agent read-only review finds no unresolved Critical/High runtime findings in the implemented scope.
