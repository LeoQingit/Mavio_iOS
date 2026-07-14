# Close Android app-owned refresh work and fence store publication

Status: ready-for-agent
Type: AFK
Priority: P1

## Parent

- Plan: `docs/superpowers/plans/2026-07-14-final-runtime-auth-cancellation-remediation.md` Task 1
- Evidence: `.superpowers/sdd/validation-android-auth-triad.md`

## What to build

Make Android app auth teardown own and globally drain its default refresh coordinator, linearize close-sensitive `UserCore` writes through an owner-scoped boundary, and reject post-close replacement-token publication when the authorized refresh gate no longer matches the current generation.

## Acceptance criteria

- [ ] Default production app auth owns and globally closes/drains its refresh coordinator.
- [ ] Explicitly injected shared coordinators remain borrowed.
- [ ] Retired refresh scopes cannot outlive owned `closeAndDrain()`.
- [ ] Close wins before login commit and terminal cleanup store mutation.
- [ ] Already-authorized refresh commit-through-close remains valid.
- [ ] A closed coordinator cannot substitute a newer account token during revalidation.
- [ ] Full app/network auth suites and independent review pass.

## Blocked by

None.

