Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Verify the integrated runtime parity follow-up across iOS and Android. Run the full relevant test suites, check submodule state, and perform a final code review focused on runtime regressions and accidental scope creep.

## Acceptance criteria

- [ ] iOS `swift test` passes in `Packages/MavioNetwork`.
- [ ] Android `:mavio-network:test` passes with JDK 17.
- [ ] Android `:mavio-app-networking:test` passes with JDK 17.
- [ ] Git whitespace checks pass for iOS root, iOS network, Android root, and Android network.
- [ ] Submodule status shows parent roots pointing at the new network commits.
- [ ] Final code review reports no unresolved Critical or Important findings.

## Blocked by

- `docs/superpowers/issues/2026-06-26-network-runtime-governance-cleanup.md`
