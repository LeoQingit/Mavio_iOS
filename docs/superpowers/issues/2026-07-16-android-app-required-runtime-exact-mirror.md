# Make Android app required runtime governance exact

Status: in-progress
Type: AFK
Priority: P2

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-16-android-app-required-runtime-exact-mirror.md`

## Problem

`requiredAppNetworkingTests` contains 71 class/display-name identities, but
`AppNetworkingGradleSmokeTest` independently checks only 33 display names by
substring presence. A test and its registry entry can therefore be removed or
renamed together while the governance smoke test and `check` remain green.

## Decision

Replace the partial display-name list with an exact independent mirror grouped
by test class. Parse the literal Gradle registry fail-closed and compare complete
identity sets while separately rejecting duplicate classes and duplicate display
names. Keep the existing runtime listener as the execution proof.

## Acceptance criteria

- [ ] The smoke guard exactly mirrors all 71 current required identities across
  all three test classes.
- [ ] Missing, extra, renamed, duplicate, and class-substituted identities turn
  the guard red.
- [ ] Malformed, duplicated, or unterminated Gradle registry literals fail
  closed.
- [ ] Required test absence, skip, or failure remains a hard task failure.
- [ ] No production runtime or public API changes.
- [ ] Focused smoke, required app-networking tests, full module tests, coverage,
  and `check` pass, followed by independent review when agents are available.

## Exclusions

- No GitHub/remote CI changes.
- No changes to network runtime behavior or the separately deferred findings.
