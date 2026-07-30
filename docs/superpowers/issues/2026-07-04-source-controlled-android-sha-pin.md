# Android Ref Pin File

Status: complete

## What to build

Replace mutable GitHub repository-variable Android SHA selection with `.github/network-ci/android-ref.txt`, containing one full 40-character Android commit SHA.

## Acceptance criteria

- [x] Re-running the same iOS commit cannot silently test a different Android commit.
- [x] Workflows still validate the Android checkout as a full commit SHA.
- [x] Cross-repo update workflow is documented.

## Resolution

Resolved via `.github/network-ci/android-ref.txt`; future Android parity changes must update that file to the published Android commit SHA.
