# Protocol Header Typed Policy Follow-Up

Status: needs-triage

## What to build

Decide and implement a typed policy for protocol-managed request headers such as content length and hop-by-hop transport headers. The current user decision for the production remediation pass is to avoid this behavior change and track it separately.

## Acceptance criteria

- [ ] Decide which protocol-managed headers are always stripped.
- [ ] Decide how legitimate `Content-Length` use cases express intent without arbitrary header passthrough.
- [ ] Preserve GCS/Gemini upload behavior through a typed API or equivalent safe mechanism.
- [ ] Add regression tests proving conflicting transfer headers cannot be emitted by normal endpoint construction.

## Blocked by

Requires human API decision.
