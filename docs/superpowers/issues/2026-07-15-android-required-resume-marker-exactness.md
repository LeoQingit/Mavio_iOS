# Make Android state-waiter resume marker exact

Status: in-progress
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 3
- Review evidence: `mavio_ios/.superpowers/sdd/final-review-red-team.md`

## What to build

Make the required-runtime source guard reject duplicate `continuation.resume(Unit)` calls inside the singular state-waiter helper while preserving every existing exact registry and source-policy invariant.

## Acceptance criteria

- [x] The guard requires exactly one `continuation.resume(Unit)` in `resumeStateWaiter(...)`.
- [x] A mutation that inserts a second resume call deterministically fails the guard.
- [x] `completeResume` and rejection-retry patterns remain forbidden.
- [x] The final required-test count, class ownership, and independent identity mirror are exact and duplicate-free.
- [x] The required and full Android network gates pass, followed by independent review.

## Evidence

- Commits: `0da4c26`, `d3fd56e`, and `ddd8010`.
- The original duplicate mutation, inline-comment decoy, duplicate-helper decoy, and block-comment decoy each witnessed RED before the corresponding guard hardening.
- The final guard requires a unique helper marker, raw exact resume count, the exact normalized helper body, and retains both forbidden-token checks.
- Smoke `4/4`, required `73/73`, and full gate normal `673` plus required `73` passed with one existing real-backend assumption skip.
- Final governance re-review approved with zero Critical, Important, or Minor findings.
- Status remains `in-progress` until Task 5 records parent-gitlink integration and final multi-agent verification.

## Blocked by

- `docs/superpowers/issues/2026-07-15-android-terminal-progress-fallback-overload.md`
