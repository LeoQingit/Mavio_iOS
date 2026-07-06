## What to build

Update stale review/pin documentation and record policy/API decisions as explicit HITL backlog instead of mixing them into runtime fixes.

## Acceptance criteria

- [ ] Current network review README lists the actual iOS Android pin `ea16dd2e807c76aeb526c3747b9928fb4709cfda`.
- [ ] Final verification docs distinguish latest substantive commits from pin-only commits.
- [ ] HITL issue exists for GitHub branch protection and required checks on all three main branches.
- [ ] HITL issue exists for standalone `MavioNetworkAndroid` CI.
- [ ] HITL issue exists for production SPKI/certificate pinning policy.
- [ ] HITL issue exists for public API naming/deprecation of unpinned external HTTPS constructors.
- [ ] HITL issue exists for public `uploadData` payload limit semantics.

## Blocked by

None - can start immediately.
