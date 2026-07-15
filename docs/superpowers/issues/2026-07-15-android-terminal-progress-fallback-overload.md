# Bound Android terminal progress fallback overload

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 2
- Review evidence: `mavio_android/mavio-network/.superpowers/sdd/final-review-transport-resources.md`

## What to build

Move saturated successful terminal progress off transport execution onto a two-worker, eight-queue bounded fallback lane. When that lane is full, drop terminal progress without failing or blocking the completed business request.

## Acceptance criteria

- [ ] A real same-host `Dispatchers.Unconfined` upload cannot run terminal observer code inside OkHttp `onResponse`.
- [ ] The fallback lane has exactly two daemon workers and exactly eight queued tasks with no caller-runs or overflow queue.
- [ ] The eleventh concurrent fallback is dropped while the decoded business response still succeeds.
- [ ] Accepted fallback callbacks retain fatal identity and cancellation/failure paths emit no terminal value.
- [ ] Both regressions are mandatory exact identities in `requiredNetworkTests` and its independent mirror.
- [ ] The Android contract records terminal progress as best effort only after bounded fallback overload.
- [ ] Focused, required, and full Android network gates pass, followed by independent review.

## Blocked by

- `docs/superpowers/issues/2026-07-15-android-progress-fatal-late-cancellation.md`
