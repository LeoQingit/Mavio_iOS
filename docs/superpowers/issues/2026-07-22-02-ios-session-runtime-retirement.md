# Retire every session runtime safely before local deletion

Status: complete
Type: AFK
Priority: P2

## What to build

Expose one identity-fenced session-deletion operation that safely retires queued, downloading, preparing, analyzing, paused, failed, and completed sessions before committing their recoverable local deletion.

## Acceptance criteria

- [ ] The coordinator accepts a session ID plus the captured signed-in identity and serializes deletion with existing scheduler operations.
- [ ] A queued target is removed from scheduler priority and can never start after deletion.
- [ ] An active or already-cancelling target is cancelled and fully drained before its local directory is staged for deletion; the next eligible session still starts according to existing priority rules.
- [ ] Failed-priority, paused, and completed targets can be removed without disturbing unrelated scheduler state.
- [ ] Any thumbnail generation for the target is cancelled and drained, and its in-memory thumbnail cache entry is evicted before storage commits.
- [ ] Any in-flight recording writer finalization associated with the target reaches a terminal result before storage commits, even if the analysis worker waiting on it was cancelled.
- [ ] Immediately before the destructive commit, the current identity must still match the captured identity and the published target must still belong to that user.
- [ ] A committed store deletion removes the session and all target-only coordinator state; deleting the last session leaves the published session collection empty.
- [ ] A pre-commit storage failure is returned to the caller and retains the session row and path metadata, with no false success publication.
- [ ] Focused scheduler and coordinator tests cover every runtime state, writer/thumbnail draining, identity replacement, failure retention, and unaffected-session progress.

## Blocked by

- `docs/superpowers/issues/2026-07-22-01-ios-recoverable-session-deletion.md`

## Verification

- Implemented through `f3590a4` and approved by independent spec and quality reviews.
- Selected scheduler/coordinator/store suites: 220/220 passed; low-level writer/preparation suites: 38/38 passed.
- Final `MavioTests` gate: 1322 passed, 0 failed; generic iOS Simulator build succeeded.
