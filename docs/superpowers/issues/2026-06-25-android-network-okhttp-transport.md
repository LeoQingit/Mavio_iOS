# Android Network OkHttp Transport

Status: superseded-by-implemented-port

## What to build

Implement the internal OkHttp transport path with streaming response body collection, response body limits, diagnostic retained bodies, upload data/file request bodies, progress reporting, and coroutine cancellation mapping. This slice should make real HTTP execution available without exposing raw request transport as public API.

## Acceptance criteria

- [ ] OkHttp transport is internal to the core network module.
- [ ] Responses are streamed and body limits are enforced during reading instead of reading the full body eagerly.
- [ ] Ordinary responses exceeding the endpoint body limit fail with the expected network error.
- [ ] Diagnostic and terminal response body retention follows current iOS semantics.
- [ ] Upload data and file bodies are supported.
- [ ] Upload progress is monotonic, reports completion on success, and does not report completion after cancellation.
- [ ] Coroutine cancellation cancels the active OkHttp call and propagates cancellation rather than wrapping it as a network failure.
- [ ] Public production callers still cannot bypass the endpoint pipeline through raw transport.
- [ ] Focused OkHttp transport, body limit, upload, and cancellation tests pass.

## Blocked by

- `docs/superpowers/issues/2026-06-25-android-network-request-security.md`

## Superseded

This was an initial Android port slice. OkHttp transport, streaming body limits, upload bodies/progress, cancellation mapping, and raw transport API guards have since been implemented and covered by later Android runtime and strict-review issues. Retain this file as original slice history.
