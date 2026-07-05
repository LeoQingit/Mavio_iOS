Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Verify the integrated runtime parity follow-up across iOS and Android. Run the full relevant test suites, check submodule state, and perform a final code review focused on runtime regressions and accidental scope creep.

## Acceptance criteria

- [x] iOS `swift test` passes in `Packages/MavioNetwork`.
- [x] Android `:mavio-network:test` passes with JDK 17.
- [x] Android `:mavio-app-networking:test` passes with JDK 17.
- [x] Git whitespace checks pass for iOS root, iOS network, Android root, and Android network.
- [x] Submodule status shows parent roots pointing at the new network commits.
- [x] Final code review reports no unresolved Critical or Important findings.

## Blocked by

- `docs/superpowers/issues/2026-06-26-network-runtime-governance-cleanup.md`

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Verified `swift test` in `Packages/MavioNetwork`: 356 tests, 0 failures.
- Verified Android JDK 17 tests: `:mavio-network:test` and `:mavio-app-networking:test` completed with `BUILD SUCCESSFUL`.
- Verified `git show --check --stat --oneline HEAD` in iOS root, iOS network submodule, Android root, and Android network submodule.
- Verified iOS root points `Packages/MavioNetwork` at `643869994d373dd84345a8a4602c29a03392ab1a`; Android root points `mavio-network` at `d1ca57dd8489f7296e85d75834a9f45bba43d948`.
- Final reviewer reported no Critical findings. The only Important finding was a stale Android plan reference to the removed refresh discard API; fixed in Android root commit `c5d8055`.
