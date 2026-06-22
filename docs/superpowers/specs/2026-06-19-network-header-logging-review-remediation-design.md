# Network Header And Logging Review Remediation Design

> **Status 2026-06-19:** Implemented and verified. This design is retained as execution/audit context.

## Context

The latest strict MavioNetwork review found one P2 and two P3 issues after previous hardening work:

- P2: malformed HTTP header field names such as `Authorization `, `Cookie `, and `X-Forwarded-For\t` can bypass managed-header stripping because header names are compared before grammar validation.
- P3: `NetworkLogEvent.description` directly interpolates public string fields, allowing CR/LF/control-character log injection by direct public API callers.
- P3: the source probe guarding `ManagedURLSession` raw session exposure only rejects `public let urlSession: URLSession`, missing `public var`.

No HITL product decision is required. The safe default is to drop invalid header field names, sanitize textual log fields at render time, and tighten source probes.

## Decisions

### Header Field Names

Only RFC-style HTTP token field names are accepted when merging user-provided endpoint headers. Valid characters are ASCII letters, digits, and `!#$%&'*+-.^_`|~`. Names containing whitespace, colon, tab, newline, non-ASCII, empty strings, or other separators are dropped before exclusion checks and before insertion into `URLRequest`.

Managed framework headers continue to be stripped by case-insensitive comparison and `x-forwarded-` prefix checks after the field name has passed grammar validation. Framework-owned headers that are set internally remain known-valid constants.

### Log Event Description

`NetworkLogEvent.description` remains a one-line key/value summary. Each public string field rendered into the description is sanitized by replacing CR, LF, tabs, other control characters, and whitespace runs with `_`, then trimming leading/trailing `_`. The message field is rendered as `message=<sanitized>` rather than as bare text, so public callers cannot add fake standalone `key=value` tokens.

The sanitizer is intentionally presentation-only. Stored event fields remain unchanged so tests and in-memory structured logging can still inspect original values.

### Managed Session Source Probe

The test guarding `ManagedURLSession` raw `URLSession` exposure rejects both `public let urlSession: URLSession` and `public var urlSession: URLSession`. The production code already keeps raw `urlSession` internal; this change strengthens the regression net.

## Testing

- Add failing XCTest coverage for malformed Mavio and external endpoint headers.
- Add failing XCTest coverage for `NetworkLogEvent.description` with newline, tab, control-character, leading/trailing whitespace, and pseudo-field payloads.
- Add a source-probe regression that rejects both public `let` and public `var` raw session exposure patterns.
- Run targeted tests first, then full package tests, strict concurrency, app wiring tests, stale scans, and final review.
