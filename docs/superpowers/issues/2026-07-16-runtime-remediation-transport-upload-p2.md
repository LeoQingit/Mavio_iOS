# Runtime Remediation Phase 4: Transport And Upload P2

Status: completed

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

## Resolution

- Android HTTP/2 containment and owned-close work completed through parent
  `bb752fc`; upload preflight and its observed-fatal gate blocker completed
  through parent `2d9ff4c`.
- iOS retired sign-out package commits: `363ec07` and test-strengthening
  `fe1f73e`; parent registry/gitlink commit: `0d64c84`.
- Android retired sign-out nested commit: `7f60939`; parent gitlink commit:
  `7d5580e`.
- Both platforms cover accepted 204, accepted 401, rejected 503, and ordinary
  transport failure before and after the checkpoint. Android additionally
  proves JVM-fatal identity wins before cancellation arbitration.
- Independent nested/package and parent reviews are clean. iOS mutation testing
  proves the post-checkpoint test fails if the production hook is removed.
- Final phase gate passed: iOS package 666/666; iOS app 210/210; Android network
  737 with one existing non-required skip; Android required 113/113; Android app
  250/250; all four cross-platform unit-gate phases passed.
- API-26 runtime remains explicitly unavailable because no API-26 device or
  image is installed; source, assembly, and packaged DEX controls passed.
- Final iOS default-option upload preflight follow-up is package `f407aee`,
  parent `8a60cbe`; missing, directory, and unreadable inputs fail before
  progress or transport. The focused and full `667/667` package gates pass.
