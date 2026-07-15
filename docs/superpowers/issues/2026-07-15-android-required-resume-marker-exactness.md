# Make Android state-waiter resume marker exact

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 3
- Review evidence: `mavio_ios/.superpowers/sdd/final-review-red-team.md`

## What to build

Make the required-runtime source guard reject duplicate `continuation.resume(Unit)` calls inside the singular state-waiter helper while preserving every existing exact registry and source-policy invariant.

## Acceptance criteria

- [ ] The guard requires exactly one `continuation.resume(Unit)` in `resumeStateWaiter(...)`.
- [ ] A mutation that inserts a second resume call deterministically fails the guard.
- [ ] `completeResume` and rejection-retry patterns remain forbidden.
- [ ] The final required-test count, class ownership, and independent identity mirror are exact and duplicate-free.
- [ ] The required and full Android network gates pass, followed by independent review.

## Blocked by

- `docs/superpowers/issues/2026-07-15-android-terminal-progress-fallback-overload.md`
