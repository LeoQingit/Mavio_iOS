> **Superseded 2026-06-19:** Use `docs/superpowers/specs/2026-06-19-network-p2-p3-final-remediation-design.md` as the active design. This earlier hardening pass is retained only for audit history.

# MavioNetwork P2/P3 Hardening Design

## Context

This change remediates the remaining P2/P3 findings from the stricter network-framework review. The project accepts breaking changes and follows a green engineering strategy: remove unsafe compatibility paths instead of preserving historical API shapes.

## Decisions

### Request Trust Boundaries

GCS and Gemini resumable upload URLs must be validated against their percent-encoded path, not only Foundation's decoded `path`. A valid upload URL is HTTPS, has no user info or fragment, uses the exact expected host, and has a path equal to `/upload` or beginning with `/upload/` without encoded slashes, encoded backslashes, controls, or raw/decoded dot segments.

External endpoints keep explicit `Authorization` because that is required for some third-party APIs, but they must not receive ambient transport headers such as `Cookie`, `Set-Cookie`, `Host`, `Forwarded`, `X-Forwarded-*`, or `Proxy-Authorization`. External `URLRequest` values must also set `httpShouldHandleCookies = false` so an opt-in shared cookie session cannot leak cookies to third-party upload URLs.

### Cancellation Side Effects

Refresh-failure notification is a session-mutating side effect. Every route to `onRefreshFailed()` checks task cancellation immediately before the report gate and again before the provider callback. Custom decoders are allowed to observe cancellation after doing work, so the pipeline checks cancellation after a decoder returns and before returning a response.

Direct `URLSessionNetworkSession.upload` checks cancellation before starting work and before missing-file fallback progress. Progress reporters expose a cancellation path so queued callbacks after cancellation do not retain or call user progress closures.

### Lifecycle and Error Payloads

`ManagedURLSession` owns invalidation. Its raw `URLSession` is no longer public; consumers use managed methods and a safe read-only `configuration` snapshot when they need inspection. `URLSessionNetworkSession` can still consume the raw session internally.

Mavio `401` handling builds a small failure metadata value before any refresh await. That value includes the truncated retained body plus a backend summary decoded from the original response bytes. Oversized backend envelopes keep safe diagnostic metadata without retaining oversized raw body content or losing the backend code/message summary.

### Logs, Progress, and Docs

Logged URLs already redact sensitive query items. Upload session IDs in known upload paths are now redacted as path data. Retry attempts are logged once: if a nested retry attempt already logged its failure, the outer refresh flow rethrows without logging a duplicate.

Historical superseded docs and plans keep their content for archaeology, but the superseded warning must be the first content in the file when the file mentions obsolete APIs.

## Testing

Tests are added before implementation for:

- Encoded slash, backslash, and dot-segment upload URL rejection.
- External header stripping and external cookie handling disablement.
- Upload-path log redaction.
- Refresh failure cancellation before `onRefreshFailed()`.
- Custom decoder cancellation after decode return.
- Direct upload pre-cancellation and missing-file cancellation behavior.
- Oversized Mavio `401` backend summary preservation.
- Public raw `ManagedURLSession.urlSession` removal with safe configuration inspection.
- Retry failure duplicate-log suppression.
- Queued progress closure release after cancellation.

Primary verification command: `swift test --package-path Packages/MavioNetwork`.
