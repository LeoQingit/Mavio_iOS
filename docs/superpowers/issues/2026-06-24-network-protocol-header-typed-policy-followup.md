# Protocol Header Typed Policy Follow-Up

Status: blocked-needs-human-api-decision

## What to build

Decide and implement a typed policy for protocol-managed request headers such as content length and hop-by-hop transport headers. The current user decision for the production remediation pass is to avoid this behavior change and track it separately.

## Acceptance criteria

- [ ] Decide which protocol-managed headers are always stripped.
- [ ] Decide how legitimate `Content-Length` use cases express intent without arbitrary header passthrough.
- [ ] Preserve GCS/Gemini upload behavior through a typed API or equivalent safe mechanism.
- [ ] Add regression tests proving conflicting transfer headers cannot be emitted by normal endpoint construction.

## Blocked by

Requires human API decision.

## Triage

2026-06-29 triage: keep blocked. This is not a narrow bugfix; it changes how endpoint authors express protocol-managed request metadata across iOS and Android.

Current behavior intentionally preserves some upload-critical protocol headers:

- iOS package tests assert upload endpoint construction can carry `Content-Length` and `Content-Range` for chunked upload flows.
- Android endpoint preparation tests currently preserve protocol headers for external requests for iOS parity.
- GCS/Gemini upload behavior depends on safe expression of headers such as `Content-Range`; replacing arbitrary passthrough requires a typed API or equivalent cross-platform contract.

Recommended first-principles design direction for the future decision:

- Treat product/application headers and transport/protocol metadata as separate concepts.
- Strip caller-supplied hop-by-hop or transport-owned headers from normal endpoint `headers`.
- Provide typed upload/request metadata for legitimate `Content-Length`, `Content-Range`, content type, resumable-upload commands, and equivalent provider-required headers.
- Encode the final allowed/stripped lists in a shared fixture so iOS and Android cannot drift.

Do not implement until the maintainer chooses the cross-platform API shape and migration path.
