# Network Production Risk Remediation Design

## Status

Approved for implementation planning.

## Context

A strict multi-agent review of the network framework found no directly exploitable Critical issue, but did identify production risks around lifecycle cancellation, auth retry memory/traffic bounds, replay semantics, credential handling, external destination validation, and upload file consistency. The current codebase already has substantial hardening and tests, so this design keeps the remediation focused on concrete behavior changes that reduce production risk without broad rewrites.

## Goals

- Fix production risks that can cause memory/resource retention, repeated side effects, credential leakage, anonymous auth downgrade, unsafe external literal hosts, or inconsistent upload requests.
- Preserve existing call-site ergonomics where the user explicitly rejected a larger API change.
- Add regression tests before implementation for each behavior change.
- Track deferred governance and API-shape work as local markdown issues.

## Non-Goals

- Do not introduce global upload maximum size, MIME allowlists, staging copies, or allowed-root checks. Those are caller policy.
- Do not remove the public no-allowlist `ExternalDestination.https(_:)` API in this pass.
- Do not implement a typed protocol header API in this pass. The current user decision is to document and test the risk, then track it as follow-up.
- Do not complete broad source-shape test cleanup or historical plan cleanup in this pass.

## Approved Approach

Use targeted remediation in the network package and app request layer:

1. Support cancel escalation after graceful session invalidation.
2. Add a separate diagnostic body cap for initial refreshable 401 responses.
3. Split auth replay semantics from transport retry semantics.
4. Fail fast when Mavio authenticated endpoints cannot obtain a non-empty token.
5. Strip explicit `Authorization` from external destinations by default.
6. Harden external IPv6 literal rejection for non-public/reserved ranges.
7. Add upload-file consistency checks for file-backed endpoints whose request headers were derived from a file-size snapshot.

The work will be split into local markdown issues under `docs/superpowers/issues/` and implemented from an implementation plan using TDD and subagent-driven development.

## Detailed Design

### Managed Session Invalidation

`ManagedURLSession` should model lifecycle state as active, finishing, or cancelled rather than a single invalidated boolean.

- `finishTasksAndInvalidate()` transitions active to finishing and calls `URLSession.finishTasksAndInvalidate()`.
- `invalidateAndCancel()` transitions active or finishing to cancelled and calls `URLSession.invalidateAndCancel()`.
- Repeated calls remain idempotent.
- `deinit` should still call `invalidateAndCancel()` unless the state is already cancelled. This allows cleanup to force-cancel a session that was only finishing.

### Auth 401 Diagnostic Body Cap

Initial refreshable 401 responses need enough retained body to classify unauthorized errors and preserve diagnostic metadata, but they must not be allowed to stream unbounded data before refresh.

Add a framework-owned cap for auth diagnostic bodies. The cap should default to `NetworkError.maxRetainedBodyBytes` unless a smaller constant is introduced for this exact use. When an initial refreshable 401 exceeds the diagnostic cap:

- Stop reading the response by cancelling the task.
- Retain only capped diagnostic bytes.
- Preserve observed/truncated metadata as accurately as the transport path allows.
- Continue the auth refresh/replay decision instead of treating this initial 401 as an endpoint body-limit failure.

Terminal retry 401 responses keep the existing endpoint body-limit semantics and refresh failure notification behavior.

### Auth Replay vs Transport Retry

`EndpointReplayPolicy` should only answer whether auth 401 replay is allowed. Transport retry should be represented separately.

Add an endpoint transport retry policy with a conservative default:

- Automatic transport retries are allowed for the same behavior currently considered automatic replay-safe: GET + plain task.
- POST/PUT/PATCH/upload endpoints marked `.replaySafe` for auth replay do not automatically retry transient transport failures.
- Explicit transport retry remains possible through a dedicated endpoint policy. The implementation should avoid adding broad idempotency-key machinery in this pass.

### Auth Fail-Fast

For `.mavio` destinations with auth other than `.none`, sending without a non-empty token should fail locally before a network request is performed.

- Missing `authSession` for an authenticated Mavio endpoint fails before request execution.
- Empty or missing token from `.refreshable` or `.noRefresh` fails before request execution.
- `.auth: .none` endpoints are unchanged.
- `refreshTokenIfNeeded()` behavior without auth session should remain compatible unless implementation requires a narrow adjustment; the preferred behavior is to keep the current unauthorized error.

### External Authorization Handling

External destinations should not receive explicit `Authorization` headers by default. This avoids accidental first-party bearer leakage to third-party hosts.

- Strip `Authorization` for external destinations.
- Continue stripping ambient proxy/cookie/forwarded headers.
- Preserve explicit non-authorization credentials such as `x-goog-api-key`.
- Third-party bearer support is deferred to a future explicit credential policy.

### External IPv6 Literal Hardening

Extend external literal host checks so non-public IPv6 ranges are rejected consistently. The denial set should include at least:

- Unspecified and loopback.
- Link-local.
- Unique local.
- Multicast.
- Site-local.
- Documentation range.
- Reserved ranges that should not be treated as public internet destinations.
- IPv4-mapped or compatible forms whose embedded IPv4 address is private or reserved.

Exact host allowlist behavior remains case-insensitive exact match.

### Upload File Consistency

No global upload size, MIME, staging, or root-directory policy will be added.

The framework should enforce a request-construction invariant: if a file-backed endpoint computes `Content-Length` from a local file snapshot, the upload path must still point to a regular file of the same size at send time.

- File-backed Gemini direct upload records expected file size when building the endpoint.
- Before creating the upload task, the network/session layer or prepared request path validates that the file is still regular and has the expected size.
- If the file is missing, not regular, or size changed, fail fast with `NetworkError.invalidRequest`.
- `.uploadData` does not need this consistency check because the bytes are already captured.

## Testing

Tests must be written before production changes.

Required regression tests:

- Session invalidation can upgrade from finish to cancel and repeated calls are idempotent.
- Managed-session initial refreshable 401 with large/no-length body is capped, does not retain full data, and still reaches refresh/replay logic.
- Terminal retry 401 over the body limit still fails with `responseTooLarge` and reports refresh failure once.
- `.replaySafe` POST/upload does not transport-retry by default on transient failure.
- Explicit transport retry policy enables retry only when selected.
- Authenticated Mavio endpoints fail before session execution when no non-empty token is available.
- External prepared requests strip `Authorization` but keep `x-goog-api-key`.
- External destination rejects the selected IPv6 literal cases.
- File-backed Gemini upload fails when file size changes between endpoint creation and send.

Verification command:

```bash
swift test --package-path Packages/MavioNetwork
```

Run app wiring tests where the local simulator environment supports them. If unavailable, report the reason explicitly.

## Issue Breakdown

Production remediation issues:

1. Session invalidation upgrade.
2. Auth 401 diagnostic body cap.
3. Auth replay vs transport retry split.
4. Auth fail-fast and external Authorization stripping.
5. ExternalDestination IPv6 literal hardening.
6. Upload file consistency check.

Follow-up governance issues:

7. Protocol header typed policy follow-up.
8. Network test/documentation governance follow-up.

## Self-Review

- No placeholder requirements remain.
- User decisions are reflected: no protocol header API change in this pass, no upload maximum/MIME/root policy, and no public external API removal.
- Each production risk has a corresponding issue and test direction.
- Deferred work is explicitly tracked rather than silently dropped.
