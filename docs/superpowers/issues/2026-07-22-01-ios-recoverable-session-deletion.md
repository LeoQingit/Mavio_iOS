# Recoverably delete one app-owned analysis session

Status: complete
Type: AFK
Priority: P2

## What to build

Provide a recoverable local deletion boundary for one owned analysis session. A successful logical deletion must make the session immediately undiscoverable without risking a partially removed live directory, while leftover deletion data can be purged safely on a later load.

## Acceptance criteria

- [ ] Deletion verifies that the target session exists and belongs to the expected owner before changing storage.
- [ ] The logical commit is a same-volume move of the complete app-owned session directory to a hidden deletion tombstone; it does not delete individual live artifacts in place.
- [ ] A staging/move failure is reported and leaves the original session directory intact and discoverable.
- [ ] Once staging succeeds, purge failure does not resurrect the session or turn the committed deletion into a user-visible failure.
- [ ] A later store load retries removal of hidden deletion tombstones without preventing valid sessions from loading.
- [ ] Deleting one session leaves all other owners and sessions unchanged.
- [ ] Only files below Mavio's account-scoped analysis-session storage are targeted; original Photos assets and videos already exported to Photos are outside the deletion boundary.
- [ ] Focused store tests cover successful deletion, staging failure, deferred purge/recovery, isolation, and existing store regressions.

## Blocked by

None - can start immediately.

## Verification

- Implemented in `7fe3da9c` and approved by independent spec and quality reviews.
- `AnalysisSessionStoreTests`: 48/48 passed.
- Final `MavioTests` gate: 1322 passed, 0 failed; generic iOS Simulator build succeeded.
