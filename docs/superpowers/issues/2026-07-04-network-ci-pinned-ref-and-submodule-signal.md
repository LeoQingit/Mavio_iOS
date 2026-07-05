Status: complete

## What to build

Harden iOS CI signal around submodule checkout and pinned Android ref usage while keeping Android wrapper validation executable in the Android repository.

## Acceptance criteria

- [x] iOS jobs that run package tests checkout submodules recursively.
- [x] CI validator fails if the recursive checkout requirement is removed.
- [x] The plan/docs state that Android changes must be pushed and `.github/network-ci/android-ref.txt` advanced before iOS CI is a valid parity signal.

## Resolution

Resolved. The Android checkout pin is `.github/network-ci/android-ref.txt`; update that file to the published Android commit SHA whenever Android parity changes are required by iOS CI.

## Completion note

The Android wrapper validation script is now part of the Android repository. Remote iOS CI reads the Android commit from `.github/network-ci/android-ref.txt`.
