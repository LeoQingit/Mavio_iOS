# Add full-row opening and confirmed swipe deletion to Home sessions

Status: complete
Type: AFK
Priority: P2

## What to build

Make each Home session row open from its entire bounds and add native trailing swipe deletion. Both tapping the green delete action and committing a full swipe must first present the app's existing destructive-confirmation style, then delete only after explicit confirmation.

## Acceptance criteria

- [ ] The complete visible bounds of a session row are one tap target that opens that session through the existing route policy.
- [ ] Rows use native trailing `.swipeActions` with `allowsFullSwipe` enabled, a trash icon, and the app theme green.
- [ ] Neither the delete-action tap nor full-swipe completion directly deletes; both capture the same session request and present the same confirmation.
- [ ] The confirmation uses the existing in-app destructive modal style with title `Delete this session?`, message `This permanently deletes this session and all its clips.`, primary action `Delete`, and secondary action `Cancel`.
- [ ] Cancel dismisses the modal without deleting; confirm is single-shot and invokes the identity-fenced coordinator operation for the captured session.
- [ ] While presented, the modal blocks the underlying page, tab bar, external toasts, and credit notices, and it dismisses if the signed-in identity changes.
- [ ] Success removes the row with no success toast; deleting the final row hides the entire `Your Sessions` section and preserves the existing no-sessions layout.
- [ ] Failure retains the row and presents the warning toast `Couldn't delete session. Try again.`
- [ ] Interaction and presentation tests cover request capture, single-shot confirm/cancel, full-row hit testing, modal blocking, exact copy, full-swipe configuration, success, and failure; focused regressions and a simulator build pass.

## Blocked by

- `docs/superpowers/issues/2026-07-22-02-ios-session-runtime-retirement.md`

## Verification

- Implemented through `3f5aebb` and approved by repeated independent spec and quality reviews.
- Focused UI/coordinator/credits suites: 239/239 passed; generic iOS Simulator build succeeded.
- Final `MavioTests` gate: 1322 passed, 0 failed; final two-axis review reported no blocking findings.
