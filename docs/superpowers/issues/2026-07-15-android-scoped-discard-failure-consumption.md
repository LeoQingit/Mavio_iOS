# Consume Android scoped discard failures exactly once

Status: in-progress
Type: AFK
Priority: P2

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-scoped-discard-failure-consumption.md`

## Problem

A borrowed auth session's `closeAndDrain()` can deliver a discard failure from
its retired refresh flight. The same failure is also retained in the shared
coordinator's global `unobservedDrainFailures`, so a later global
`closeAndDrain()` throws an error that has already been observed and retains its
object graph until global shutdown.

Non-draining scoped `close()` intentionally has no failure observer. Its
background discard failure must remain available to the later global drain.

## Decision

Treat queued drain failures as owned records, not bare throwables. Tag each
record with its originating refresh scope and flight. Remove only the record
that a scoped draining close actually observes; caller cancellation does not
consume it. Non-draining scoped close leaves the record untouched for global
drain.

Do not remove failures by message/equality and do not disable all scoped failure
recording. All ownership transitions remain under the coordinator mutex.

## Acceptance criteria

- [ ] Borrowed scoped `closeAndDrain()` throws the original discard failure.
- [ ] A later global `closeAndDrain()` succeeds after that scoped observer has
  consumed the record.
- [ ] Non-draining scoped `close()` leaves the same failure for global drain.
- [ ] Caller cancellation before scoped failure delivery does not consume or
  lose the failure.
- [ ] Multiple scope/failure records retain deterministic fatal and suppression
  ordering.
- [ ] No public API or auth policy changes.
- [ ] The primary regression is required-gated; focused, coordinator, required,
  and full module checks are GREEN.

## Exclusions

- No changes to escaped callback context or old replaced-flight scoped drain.
- No changes to the other explicitly deferred runtime/privacy/input issues.
