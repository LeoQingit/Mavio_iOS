## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: complete
Label: complete

Align cross-repo pin files to the reviewed iOS/Android release pair after runtime fixes land.

## Acceptance criteria

- [x] Android `.github/network-ci/ios-ref.txt` points at reviewed iOS HEAD or the latest iOS follow-up commit required for the release pair.
- [x] iOS `.github/network-ci/android-ref.txt` points at the latest Android runtime/pin commit for this follow-up.
- [x] Both CI validators pass.

## Completion notes

- iOS `.github/network-ci/android-ref.txt` points at Android `67dccb6b36f6a9608219579712b3f049a2f14fa9`.
- Android `.github/network-ci/ios-ref.txt` points at iOS `4c9c516f7cf029ccd125d7a7e957a19a7dcd126e`.
- Android commit `9d12208b2e41f1632359a9c0eb58a83c037c472a` and iOS commit `c5dae75a46ee8ea0ea1131479a0ac9f55657ab7e` are pin-only and intentionally do not force recursive pin chasing.

## Blocked by

- `2026-07-06-p2-followup-android-gemini-forwarded-init-replay.md`
