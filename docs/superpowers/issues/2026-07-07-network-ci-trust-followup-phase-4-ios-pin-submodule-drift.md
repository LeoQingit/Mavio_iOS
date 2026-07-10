Status: ready-for-agent

## What to build

Harden iOS network CI validation so Android source checks use a clean checkout at the pinned Android ref, and iOS package tests cannot silently run a clean but uncommitted `Packages/MavioNetwork` gitlink.

## Acceptance criteria

- [ ] The validator rejects an Android sibling checkout whose `HEAD` differs from `.github/network-ci/android-ref.txt`.
- [ ] The validator rejects Android network-relevant dirty files when Android source assertions are enabled.
- [ ] The validator rejects `Packages/MavioNetwork` gitlink drift in the iOS superproject even when the submodule worktree is clean.

## Blocked by

None - can start immediately.
