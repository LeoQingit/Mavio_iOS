## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: ready
Label: ready-for-afk

Reconcile review documentation and local issue metadata so completed work is not presented as deferred or active, and pin policy is explicit.

## Acceptance criteria

- [ ] `docs/network-review/README.md` no longer lists completed iOS `NetworkClient` owned-session API work as deferred.
- [ ] Completed post-review and round2 phase issues have `Status: complete`.
- [ ] Non-canonical metadata values `Label: done`, `Status: completed`, and `Label: backlog-hitl` are normalized.
- [ ] Pin policy documents that docs-only and pin-only commits are not recursively chased unless fixtures, runtime behavior, or CI enforcement changes.
- [ ] Metadata scan shows no targeted stale markers remain.

## Blocked by

- `2026-07-06-round4-phase-4-upload-progress-initial-zero.md`
