Status: blocked-needs-publication

## What to build

Harden iOS CI signal around submodule checkout and pinned Android ref usage while keeping Android wrapper validation executable in the Android repository.

## Acceptance criteria

- [x] iOS jobs that run package tests checkout submodules recursively.
- [x] CI validator fails if the recursive checkout requirement is removed.
- [x] The plan/docs state that Android changes must be pushed and `.github/network-ci/android-ref.txt` advanced before iOS CI is a valid parity signal.

## Blocked by

Requires repository publishing for the final pinned-ref update.

## Publication note

The Android wrapper validation script currently exists as an untracked Android repository change, so remote iOS CI will not see it until the Android repo publishes that script and `.github/network-ci/android-ref.txt` advances to the published commit.
