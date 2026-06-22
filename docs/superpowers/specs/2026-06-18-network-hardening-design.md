> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-p2-p3-hardening-design.md`, `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md`, and `docs/MavioNetworkWiringNotes.md`.

# MavioNetwork Hardening Design

## Goal

Harden the existing `Endpoint<Response>` based `MavioNetwork` implementation without migrating to Moya. The change keeps the current typed endpoint model and fixes the concrete architecture, auth, upload, logging, and decoding issues found in review.

## Decision

Do not migrate to Moya for this change. The current framework already has the important Moya-like seams: typed endpoints, a provider/client pipeline, session injection for tests, destination-aware auth, custom response decoding, and upload tasks. Migrating would move the same product-specific rules into Moya plugins, request closures, or Alamofire interceptors while adding dependency and migration risk.

Instead, borrow the useful parts of the Moya design: explicit request/response hooks, predictable test seams, and narrower feature clients around vendor-specific workflows.

## Scope

This hardening pass covers:

- Case-insensitive Gemini upload header decoding.
- Explicit GCS range status modelling so complete and unknown states are not collapsed into zero uploaded bytes.
- Upload progress/session cleanup, debug trust safety, and progress clamping.
- Cancellation propagation through the pipeline.
- Refresh retry classification so transient refresh failures do not trigger logout.
- Refresh token contract cleanup so the token returned by refresh is used for retry.
- Auth header protection for Mavio destinations.
- Redacted logging through the existing `NetworkLogging` seam instead of unconditional app-side `print`.
- App facade naming cleanup where behaviour is currently misleading.

This pass intentionally does not do a broad dependency injection rewrite of the whole app. The current app is a green wiring host; a full app container can be added later when more feature modules exist.

## Architecture

`Endpoint<Response>`, `NetworkDestination`, `NetworkTask`, `ResponseDecoder`, and `NetworkSession` remain the main public model.

The pipeline gains these refinements:

1. Request preparation can use a refreshed token override for retry paths.
2. Proactive refresh returns a structured result instead of discarding all information.
3. A failed proactive refresh is not retried again on the same request after a 401.
4. Refresh failures are classified before `onRefreshFailed()` is called.
5. Cancellation is rethrown as cancellation, not wrapped as a generic request failure.
6. Logs are emitted through `NetworkLogging` with sensitive headers redacted.

Vendor-specific behaviours stay at the edge:

- Gemini upload header parsing uses `HTTPURLResponse.value(forHTTPHeaderField:)`.
- GCS check-range exposes an explicit status enum.
- GCS 308 success remains opt-in through `.gcsResumableChunk`.

## Testing Strategy

Use TDD for every behavior change. Each fix starts with a focused failing XCTest, followed by the smallest implementation that makes it pass.

The core verification command is:

```bash
swift test
```

from:

```bash
Packages/MavioNetwork
```

Host wiring tests are source-level XCTest files under `MavioTests`; they should compile with the updated API. Xcode-based host execution may be unavailable in this environment, so package tests are the hard gate and host test source updates are kept compile-oriented.

## Environment Note

The workspace root is not a git repository in this environment. Design and plan files can be written, but the usual skill requirement to commit them cannot be performed here.
> Superseded historical design. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/specs/2026-06-19-network-strict-remediation-design.md` and `docs/MavioNetworkWiringNotes.md`.
