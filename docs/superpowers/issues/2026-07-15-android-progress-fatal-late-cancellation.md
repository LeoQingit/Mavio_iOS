# Preserve Android progress fatal across later cancellation

Status: ready-for-agent
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 1
- Review evidence: `mavio_android/mavio-network/.superpowers/sdd/final-review-runtime-progress.md`

## What to build

Preserve a fatal that already owns upload-progress failure selection when a later caller, epoch, retry, decoder, or attempt-quiescence cancellation arrives. Keep native cancellation when it wins before progress fatal selection.

## Acceptance criteria

- [ ] A progress fatal selected during retry sleep is returned by exact identity after later caller cancellation.
- [ ] Cancellation during attempt quiescence cannot replace the fatal already selected as the transport result.
- [ ] Neither ordering reports the selected fatal through the uncaught fallback.
- [ ] Cancellation-first inverse controls retain native cancellation.
- [ ] Both regressions are mandatory exact identities in `requiredNetworkTests` and its independent mirror.
- [ ] Focused, required, and full Android network gates pass, followed by independent review.

## Blocked by

None - can start immediately.
