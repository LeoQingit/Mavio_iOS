Status: wontfix
Labels: network, diagnostics, security, policy

## Decision

Keep current bounded HTTP error body retention for now. Do not change retained-body redaction or minimization behavior in the current runtime parity batch.

## Deferred policy

Network error objects retain at most 256 KiB of response body for diagnostics. This is useful for backend error classification and debugging, but if a backend returns sensitive information in an error body, crash reports or debug tooling that capture error objects may expose that retained diagnostic payload.

Current rationale:

- The retained body is bounded.
- Existing behavior is covered by shared error-body fixtures.
- Changing retention semantics is a product/security observability decision, not a runtime parity bugfix.
- No production evidence has been provided that the current diagnostic retention policy is causing leakage.

## Reopen criteria

- Security policy requires redacting or dropping backend error bodies before errors leave the networking layer.
- Crash-reporting integration starts serializing retained response bodies.
- Backend error payloads are known to include regulated or credential-like data.

## Out of scope

- URL/host/path/baseURL input-defense work.
- Production TLS pinning policy.
- Gemini memory-backed upload hard cap.
