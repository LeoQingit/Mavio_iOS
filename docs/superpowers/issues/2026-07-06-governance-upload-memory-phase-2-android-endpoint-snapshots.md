## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: complete

Make Android endpoint and form-body construction snapshot caller-provided mutable collections so async request preparation cannot observe later caller mutation.

## Acceptance criteria

- [x] Mutating a source headers map after `Endpoint` construction does not change `endpoint.headers`.
- [x] Mutating a source query list after `Endpoint` construction does not change `endpoint.queryItems`.
- [x] Mutating a source form fields map after `RequestBody.Form` construction does not change `body.fields`.
- [x] Existing endpoint equality/copy behavior remains compatible with current tests.
- [x] Android `mavio-network` targeted tests pass.

## Blocked by

None - can start immediately.
