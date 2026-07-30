# Auth Transition And Login Commit Arbitration

Status: complete
Type: AFK

## What to build

Prevent cancelled or stale app-auth transitions from retiring, restoring, notifying, or reporting success into a newer session on both platforms.

## Acceptance criteria

- [x] A cancelled queued iOS auth transition never advances epoch or clears the current account.
- [x] Close revokes pending login commits that have not entered the UserCore atomic write boundary.
- [x] A newer login suppresses an older invalidation notification before dispatch.
- [x] A superseded iOS login commit returns `false` and cannot consume the newer pending commit.
- [x] Cross-platform race tests cover close, login, invalidation, and cancellation orderings.

## Blocked by

- `2026-07-11-runtime-audit-epoch-provenance.md`
