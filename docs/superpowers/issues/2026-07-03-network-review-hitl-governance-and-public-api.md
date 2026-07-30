# HITL governance and public API follow-up

Status: partially-decided

## What to build

Track findings that cannot be truthfully fixed by local source edits alone: remote CI/branch-protection enforcement, untracked workflow publication, and public raw transport execution policy.

## Acceptance criteria

- [ ] Required GitHub branch protection and workflow publication are handled by repository owners or tracked as a release-management task.
- [x] Public raw transport execution visibility is decided explicitly before any source-breaking change.
- [ ] Review reports stop marking these items as code-fixed unless remote governance/API decisions are actually complete.

## Blocked by

Remote repository governance decisions remain HITL.

## Decided on 2026-07-04

- Android auth refresh coordinator public types are supported integration API, not accidental leakage. Source contracts and KDoc must keep that boundary explicit.
- iOS `TokenRefreshCoordinator` remains public as supported advanced integration API. Source contracts and docs must keep that boundary explicit.
- Android `RetainedResponseBody.data` is removed from public API. Public consumers get safe body metadata; raw bytes remain available only to internal classifiers/diagnostics.
