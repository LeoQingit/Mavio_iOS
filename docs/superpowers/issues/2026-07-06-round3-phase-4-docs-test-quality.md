## What to build

Reconcile stale P3 docs/test-quality findings without changing deferred URL/host/path/baseURL behavior.

## Acceptance criteria

- [x] Historical final-verification issues no longer describe stale pins as current.
- [x] The 2026-06-30 strict-review recommended action list is marked historical.
- [x] Debug proxy wiring notes describe only public API behavior accurately.
- [x] Upload architecture diagrams include `UploadOptions.timeoutProfile`.
- [x] Any source-shape test cleanup is narrow and backed by existing behavior tests.

## Completion notes

- Reworded historical final-verification records so old pin values are not presented as current source of truth.
- Marked the 2026-06-30 strict-review action list as historical and pointed current routing at the resolution table and network-review README.
- Updated wiring notes to describe only public `ManagedURLSession`/`makeCustomSession(configuration:)` behavior for app callers.
- Updated Mermaid sources and rendered SVGs so `UploadOptions.timeoutProfile` is visible in the architecture diagrams.
- No source-shape test cleanup was needed.

## Blocked by

None - can start immediately.
