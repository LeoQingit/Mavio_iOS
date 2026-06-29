# iOS NetworkClient Owned Session Lifecycle Deferred

Status: deferred

## Parent

Review: 2026-06-29 Claude fourth-round verification and C8 follow-up.

## What to build

Keep C8 open without changing the public iOS `NetworkClient` API in this batch. The current gap is that convenience-created clients own a managed URLSession but do not expose a deterministic `close()` / `invalidate()` surface. Fixing that requires an API ownership decision rather than a small runtime or test-only patch.

## Acceptance criteria

- [x] No runtime or public API change is made in this batch.
- [x] C8 remains documented as an open deferred ownership issue.
- [x] A6 remains blocked on a future C8 API decision.
- [x] Per-upload timeout session invalidation tests remain separate and complete; they do not close C8.

## Blocked by

- A future maintainer decision on whether iOS should expose:
  - a minimal `NetworkClient.invalidate()` API, or
  - an explicit `ownsSession` / borrowed-owner model aligned with Android.

## Completion notes

- User selected Option A on 2026-06-29: do not change the API now.
- The follow-up should use TDD if reopened: first add deterministic owned-session invalidation tests, then introduce the smallest accepted lifecycle API.
- This issue intentionally does not cover URL/host/path/baseURL input-defense work, which remains deferred separately.
