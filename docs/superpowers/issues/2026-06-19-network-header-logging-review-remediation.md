# Network Header And Logging Review Remediation Issues

Status: complete

> **Status 2026-06-19:** Implemented and verified. This issue list is retained as execution/audit record.

## Issue 1: AFK - Reject Malformed Endpoint Header Names

## What to build

Drop user-provided endpoint headers whose field names are not valid HTTP token names before they can bypass managed-header stripping or reach `URLRequest`.

## Acceptance criteria

- [x] Malformed Mavio headers such as `Authorization `, `Cookie `, `X-Forwarded-For\t`, and `Proxy-Authorization:` are absent from prepared requests.
- [x] Malformed external ambient headers are absent from prepared requests.
- [x] Valid custom headers and explicit external `Authorization` headers still work.

## Blocked by

None - can start immediately.

## Issue 2: AFK - Sanitize NetworkLogEvent Description

## What to build

Render `NetworkLogEvent.description` as a single-line summary even when public string fields contain CR/LF/tabs/control characters or pseudo-field payloads.

## Acceptance criteria

- [x] `description` contains no newline, tab, control characters, bare message text, or separate fake field tokens from public fields.
- [x] Stored `NetworkLogEvent` field values remain unchanged.
- [x] Existing redaction behavior remains intact.

## Blocked by

None - can start immediately.

## Issue 3: AFK - Strengthen ManagedURLSession Raw Session Probe

## What to build

Strengthen the source-level regression test so future public raw `URLSession` exposure is caught whether declared as `let` or `var`.

## Acceptance criteria

- [x] The test rejects `public let urlSession: URLSession`.
- [x] The test rejects `public var urlSession: URLSession`.
- [x] Current internal raw session ownership remains valid.

## Blocked by

None - can start immediately.
