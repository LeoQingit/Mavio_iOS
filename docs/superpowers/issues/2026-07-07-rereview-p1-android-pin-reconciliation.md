Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

After code fixes pass, commit Android submodule/root changes and update iOS `.github/network-ci/android-ref.txt` so cross-repo CI validates the reviewed Android state.

## Acceptance criteria

- [x] `mavio-network` changes are committed.
- [x] Android root gitlink and root changes are committed.
- [x] iOS `android-ref.txt` points to the committed Android root SHA.
- [x] Validator reports local dirty/pin drift clearly during review.

## Verification

- Android network submodule committed: `40671c7 fix: harden network runtime parity gates`.
- Android root committed: `9512fced9ae90fa3f9c06b56091250333ed66ba5 chore: update android network hardening state`.
- iOS `.github/network-ci/android-ref.txt` updated to `9512fced9ae90fa3f9c06b56091250333ed66ba5`.
- GREEN: `ruby Scripts/validate-network-ci-config.rb` passed after pin update.
- GREEN: Android root and `mavio-network` worktrees are clean after commits.

## Blocked by

Depends on completion of Android code changes in this batch.
