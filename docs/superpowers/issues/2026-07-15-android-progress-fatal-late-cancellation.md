# Preserve Android progress fatal across later cancellation

Status: in-progress
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-15-android-final-runtime-governance-followup-design.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md` Task 1
- Review evidence: `mavio_android/mavio-network/.superpowers/sdd/final-review-runtime-progress.md`

## What to build

Preserve a fatal that already owns upload-progress failure selection when a later caller, epoch, retry, decoder, or attempt-quiescence cancellation arrives. Keep native cancellation when it wins before progress fatal selection.

## Acceptance criteria

- [x] A progress fatal selected during retry sleep is returned by exact identity after later caller cancellation.
- [x] Cancellation during attempt quiescence cannot replace the fatal already selected as the transport result.
- [x] Neither ordering reports the selected fatal through the uncaught fallback.
- [x] Cancellation-first inverse controls retain native cancellation.
- [x] Both regressions are mandatory exact identities in `requiredNetworkTests` and its independent mirror.
- [ ] Focused, required, and full Android network gates pass, followed by independent review.

## Blocked by

None - can start immediately.

## Implementation evidence

Android now preserves a mailbox-selected progress fatal over later caller, epoch, retry-sleep, decoder, or attempt-quiescence cancellation while retaining direct-fatal and cancellation-first precedence (`198bec1..6182c60`).

## Task verification

Both deterministic tests failed against the old ordering and passed after the fix. Owning classes passed `343/343`, smoke passed `4/4`, required identities passed `71/71`, and the independent task review reported no findings. The final full gate remains Task 5 evidence.
