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

- iOS `.github/network-ci/android-ref.txt` points at Android `e2fac94da2d47c928201f27bc06ec4db3c4c089b`.
- Android `.github/network-ci/ios-ref.txt` points at iOS `c1db05a86a64943200363f1ede41704337e438b3`.
- Android commit `7109e6fde4b9467f3989026c6d7be517ca4c3d11` is pin-only and intentionally does not force another iOS pin chase.

## Blocked by

- `2026-07-06-p2-followup-android-gemini-forwarded-init-replay.md`
