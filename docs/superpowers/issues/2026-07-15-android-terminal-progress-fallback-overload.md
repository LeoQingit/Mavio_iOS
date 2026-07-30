# Bound Android terminal progress fallback overload

Status: in-progress
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 2
- Review evidence: `mavio_android/mavio-network/.superpowers/sdd/final-review-transport-resources.md`

## What to build

Move saturated successful terminal progress off transport execution onto a two-worker, eight-queue bounded fallback lane. When that lane is full, drop terminal progress without failing or blocking the completed business request.

## Acceptance criteria

- [x] A real same-host `Dispatchers.Unconfined` upload cannot run terminal observer code inside OkHttp `onResponse`.
- [x] The fallback lane has exactly two daemon workers and exactly eight queued tasks with no caller-runs or overflow queue.
- [x] The eleventh concurrent fallback is dropped while the decoded business response still succeeds.
- [x] Accepted fallback callbacks retain fatal identity and cancellation/failure paths emit no terminal value.
- [x] Both regressions are mandatory exact identities in `requiredNetworkTests` and its independent mirror.
- [x] The Android contract records terminal progress as best effort only after bounded fallback overload.
- [x] Focused, required, and full Android network gates pass, followed by independent review.

## Evidence

- Runtime commit: `fdbf4a4`; Android contract: `d00b7c3`; historical decision: `d6a0420`.
- TDD: both intended REDs reproduced; focused `2/2`, adjacent `36/36`, smoke `4/4`, required `73/73`.
- Full network gate: `./gradlew check --rerun-tasks` passed with XML totals `746/0/0/1`.
- Runtime and contract reviews approved with zero Critical, Important, or Minor findings after full-gate re-review.
- Status remains `in-progress` until Task 5 records parent-gitlink integration and final multi-agent verification.

## Blocked by

- `docs/superpowers/issues/2026-07-15-android-progress-fatal-late-cancellation.md`
