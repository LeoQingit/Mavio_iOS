Status: complete
Label: complete

## What to build

Update stale review/pin documentation and record policy/API decisions as explicit HITL backlog instead of mixing them into runtime fixes.

## Acceptance criteria

- [x] Current network review README lists the actual iOS Android pin `ea16dd2e807c76aeb526c3747b9928fb4709cfda`.
- [x] Final verification docs distinguish latest substantive commits from pin-only commits.
- [x] HITL issue exists for GitHub branch protection and required checks on all three main branches.
- [x] HITL issue exists for standalone `MavioNetworkAndroid` CI.
- [x] HITL issue exists for production SPKI/certificate pinning policy.
- [x] HITL issue exists for public API naming/deprecation of unpinned external HTTPS constructors.
- [x] HITL issue exists for public `uploadData` payload limit semantics.

## Blocked by

None - can start immediately.
