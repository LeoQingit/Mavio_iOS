# Runtime Remediation Phase 4: Transport And Upload P2

Status: ready-for-agent

Severity: P2

Spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Problem

- Android replay-snapshot marker APIs are unavailable on API 26 through 36.0.
- Android expected-size mismatch emits progress before failing, unlike iOS.
- OkHttp can internally replay HTTP/2 `421` outside Mavio policy.
- Owned OkHttp close can retain an HTTP/2 socket until keep-alive expiry.
- Retired sign-out has no approved post-transport cancellation commit boundary.

## Required Behavior

- Snapshot markers use explicit UTF-8 byte APIs available from API 26.
- Complete upload preflight, including expected size, occurs before progress
  `0.0` and transport admission.
- All replay decisions are visible to Mavio replay rules and the shared budget.
- Owned close performs final eviction after call allocation release; borrowed
  resources are untouched.
- Retired sign-out checks cancellation once after transport resolution and
  before result publication. Passing that point commits the exact outcome.
- Platform-fatal failure remains dominant over that checkpoint and preserves
  its exact identity; cancellation wins only against recoverable outcomes.
- Local logout and one-shot authorization consumption never roll back.

## Non-Defects And Duplicates

- Post-commit upload progress finalization remains unchanged; add only the
  missing iOS control.
- Unforced 429/503 retries continue to reacquire a whole auth context; add only
  Android terminal-gate identity coverage.
- The separately reported five-minute HTTP/2 socket item is a duplicate of the
  owned-close defect and receives no second implementation.

## Acceptance

- API-26 compatibility is protected by source audit and runtime-discriminating
  coverage where locally available.
- Retry-disabled/non-replayable 421 test observes one wire request.
- Owned and borrowed close tests prove resource boundaries.
- Mirrored sign-out tests cover cancellation before and after the commit point.
