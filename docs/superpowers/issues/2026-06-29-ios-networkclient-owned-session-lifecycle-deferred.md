# iOS NetworkClient Owned Session Lifecycle

Status: complete

## Parent

Review: 2026-06-29 Claude fourth-round verification and C8 follow-up.

## Spec and Plan

- Spec: `docs/superpowers/specs/2026-06-29-ios-networkclient-owned-session-lifecycle-design.md`
- Plan: `docs/superpowers/plans/2026-06-29-ios-networkclient-owned-session-lifecycle.md`

## What to build

Add deterministic owned-session lifecycle semantics to iOS `NetworkClient`.
The accepted design adds `NetworkClient.close()`, `NetworkClientSessionOwnership`, and shared close state across `NetworkClient` struct copies.

## Acceptance criteria

- [x] `NetworkClient(... sessionConfiguration:)` owns its managed session and invalidates it on `close()`.
- [x] `NetworkClient(... managedSession:)` defaults to borrowed ownership and does not invalidate the supplied session on `close()`.
- [x] `NetworkClient(... managedSession:, sessionOwnership: .owned)` invalidates the supplied session on `close()`.
- [x] `close()` is synchronous, non-throwing, idempotent, and safe under concurrent calls.
- [x] Closing one struct copy closes the shared lifecycle observed by all copies.
- [x] New sends after close fail with `NetworkError.invalidRequest(reason: "Network client is closed.")` before auth or transport work.
- [x] In-flight owned URLSession requests are cancelled by `close()`.
- [x] Upload timeout profile sessions remain managed by `EndpointPipeline` and are not coupled to client lifecycle.

## Out of Scope

- URL, host, path, and base URL input-defense changes.
- iOS/Android connectivity timeout semantic alignment.
- App-level `MavioAPIClient.shared` teardown API.

## Completion notes

- User accepted the first-principles recommended design on 2026-06-29.
- Implemented with Subagent-Driven + TDD in nested `Packages/MavioNetwork` commits `61ddf91` through `ad9a1a3`.
- Focused lifecycle, full package, and strict concurrency verification passed before completion.
- This issue intentionally does not cover URL/host/path/baseURL input-defense work, which remains deferred separately.
