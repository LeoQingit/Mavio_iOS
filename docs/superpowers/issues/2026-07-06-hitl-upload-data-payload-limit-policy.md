# HITL Upload Data Payload Limit Policy

Status: complete
Label: wontfix

## What to decide

Decide whether public `uploadData` payloads need an explicit size limit, and if so define the shared limit and failure semantics for iOS and Android.

Decision recorded 2026-07-06: accept no framework-level hard cap for generic `uploadData` / Gemini memory-backed overloads. Keep these overloads documented as memory-backed small-payload APIs and recommend file-backed overloads for large uploads. Revisit endpoint-level limits only if production memory telemetry shows risk.

## Acceptance criteria

- [x] Product/backend owners define the maximum in-memory upload payload size, or explicitly accept no framework-level limit.
- [x] iOS and Android document that no framework-level memory-backed payload rejection is active under this decision.
- [x] The policy distinguishes `uploadData` from file-backed uploads and replay snapshots.
- [x] Shared fixture or mirrored tests cover the accepted behavior.
- [x] Documentation states whether large uploads should use file-backed APIs.

## Blocked by

Resolved by the 2026-07-06 no-framework-hard-cap decision.
