## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: ready
Label: ready-for-afk

Align cross-repo pin files to the reviewed iOS/Android release pair after runtime fixes land.

## Acceptance criteria

- [ ] Android `.github/network-ci/ios-ref.txt` points at reviewed iOS HEAD or the latest iOS follow-up commit required for the release pair.
- [ ] iOS `.github/network-ci/android-ref.txt` points at the latest Android runtime/pin commit for this follow-up.
- [ ] Both CI validators pass.

## Blocked by

- `2026-07-06-p2-followup-android-gemini-forwarded-init-replay.md`
