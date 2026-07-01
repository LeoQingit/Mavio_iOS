# Network P2/P3 Final Remediation Issues

Status: complete

> **Status 2026-06-19:** Implemented and verified. This issue list is retained as execution/audit record.

## Issue 1: AFK - Lock Mavio Base URL Path Invariants

## What to build

Reject raw and percent-decoded dot segments in `NetworkEnvironment.baseURL.path` while preserving valid API base prefixes such as `/v1`.

## Acceptance criteria

- [x] Raw `.` / `..` path segments are rejected.
- [x] Percent-decoded `.` / `..` path segments are rejected.
- [x] Valid base path prefixes still prepare Mavio endpoints correctly.

## Blocked by

None - can start immediately.

## Issue 2: AFK - Bound Error Context And Diagnostic Codes

## What to build

Ensure Mavio 401 bodies are bounded before refresh awaits and backend diagnostic codes are safe for telemetry.

## Acceptance criteria

- [x] Oversized 401 body retention is capped before refresh/retry suspension.
- [x] Diagnostic backend `code` values are sanitized and bounded.
- [x] Existing backend envelope decoding behavior is preserved.

## Blocked by

None - can start immediately.

## Issue 3: AFK - Make Session And Upload Configuration Strict-Concurrency Safe

## What to build

Make public configuration values immutable/Sendable and remove unsafe public raw `URLSession` ownership construction.

## Acceptance criteria

- [x] `SessionConfiguration` is immutable and strict-concurrency safe.
- [x] `ProxymanDelegate` has no mutable public callback state.
- [x] `ManagedURLSession(urlSession:)` is not public.
- [x] `UploadOptions` is immutable.
- [x] Strict concurrency package probe passes with warnings as errors.

## Blocked by

None - can start immediately.

## Issue 4: AFK - Add Testable App Network Client Wiring

## What to build

Add an internal app-client factory seam and directly test facade refresh failure behavior.

## Acceptance criteria

- [x] Tests can inspect shared production dependencies without relying on incidental private statics.
- [x] `MavioAPIClient.refreshTokenIfNeeded()` failure throws without invoking logout/session clearing.
- [x] Production shared client still uses managed session, app environment, token provider, device provider, and logger.

## Blocked by

Issue 3 if package API signatures change.

## Issue 5: AFK - Clean Historical Docs And Regression Scans

## What to build

Mark historical docs as superseded at line 1 and strengthen stale-symbol/API scans.

## Acceptance criteria

- [x] Historical specs, plans, and issues start with superseded banners.
- [x] Active scan guidance includes `docs/superpowers/plans`.
- [x] Public API source probes reject broad raw `URLSession` exposure patterns.

## Blocked by

Issues 1-4 for final scan targets.
