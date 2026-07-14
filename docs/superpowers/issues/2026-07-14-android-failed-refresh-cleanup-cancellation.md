# Preserve cancellation after Android failed refresh cleanup

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Plan: `docs/superpowers/plans/2026-07-14-final-runtime-auth-cancellation-remediation.md` Task 2
- Evidence: `.superpowers/sdd/validation-android-failure-cancellation.md`

## What to build

After failed refresh waiter/map cleanup completes in `NonCancellable`, recheck the direct caller's restored coroutine context before publishing an ordinary failure.

## Acceptance criteria

- [ ] Cancellation during failed waiter cleanup suppresses ordinary failure handling.
- [ ] Cleanup still completes and does not roll back committed state.
- [ ] Direct/wrapped fatal and cancellation taxonomy remains unchanged.
- [ ] Full `TokenRefreshCoordinatorTest` and independent review pass.

## Blocked by

None.

