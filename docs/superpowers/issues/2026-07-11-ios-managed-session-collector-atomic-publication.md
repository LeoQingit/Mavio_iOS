# iOS Managed Session Collector Atomic Publication

Status: ready-for-agent
Type: AFK

## What to build

Make delegate-backed iOS data and upload request setup linearizable with managed-session invalidation. A terminal callback that arrives during setup must be retained and delivered exactly once, and an admitted URLSession task must be visible to the delegate router before session invalidation can begin.

## Acceptance criteria

- [ ] A terminal result arriving before continuation publication is delivered promptly and exactly once.
- [ ] Managed data-task and upload-task admission atomically creates and registers the suspended task with respect to session invalidation.
- [ ] Invalidation before admission rejects task creation; invalidation after admission produces cancellation without hanging.
- [ ] Caller cancellation, delegate completion, registration failure, and body-limit termination share one terminal arbitration path.
- [ ] Terminal cleanup leaves no stale router mapping or retained collector/task graph.
- [ ] Existing public API and data/upload runtime semantics remain unchanged.
- [ ] Focused tests, the full MavioNetwork test suite, and Thread Sanitizer where supported pass.

## Blocked by

None - can start immediately.

## Design

See `docs/superpowers/specs/2026-07-11-ios-managed-session-collector-publication-design.md`.
