# Make Android app required runtime governance exact

Status: completed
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

- [x] The smoke guard exactly mirrors all 71 current required identities across
  all three test classes.
- [x] Missing, extra, renamed, duplicate, and class-substituted identities turn
  the guard red.
- [x] Malformed, duplicated, or unterminated Gradle registry literals fail
  closed.
- [x] Required test absence, skip, or failure remains a hard task failure.
- [x] No production runtime or public API changes.
- [x] Focused smoke, required app-networking tests, full module tests, coverage,
  and `check` pass, followed by independent review when agents are available.

## Exclusions

- No GitHub/remote CI changes.
- No changes to network runtime behavior or the separately deferred findings.

## Resolution evidence

- Android commit: `cbdc570`.
- RED: the old partial mirror failed the new count proof with 33 identities
  against the authoritative 71.
- The final authority and mirror each contain three classes and 71 unique
  class-qualified identities, with zero missing, extra, or duplicate entries.
- Mutation self-checks cover missing, extra, rename, duplicate display,
  class substitution, duplicate class, malformed token, duplicate declaration,
  and unterminated map cases.
- Unfiltered app-networking tests: 241, 0 failures/errors/skips.
- The required task executed 219 class-filtered tests and confirmed all 71
  registered identities, with 0 failures/errors/skips.
- `check` passed with required-test, target-presence, and JaCoCo verification.
- Three requested read-only subagents were rejected immediately by the service
  usage limit and produced no findings. A local diff/parser review completed;
  independent review remains part of the final full-project audit.
