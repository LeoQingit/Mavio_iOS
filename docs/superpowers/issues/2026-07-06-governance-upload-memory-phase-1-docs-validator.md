## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: complete

Make current network-review governance docs and the iOS CI validator agree on the active cross-repo pin mechanism, current final verification evidence, open HITL backlog, and deferred URL input-defense status.

## Acceptance criteria

- [x] `docs/network-review/README.md` points at the Round 4 and P2 follow-up final verification records.
- [x] Current HITL backlog includes still-open GitHub/CI governance issues.
- [x] Current review docs no longer present `MAVIO_ANDROID_REF` / `MAVIO_IOS_REF` as active pin guidance.
- [x] `Scripts/validate-network-ci-config.rb` fails closed if stale active pin-variable guidance is reintroduced.
- [x] Deferred URL input-defense issue blockers no longer say implementation can start immediately.
- [x] Targeted completed phase issues have top-level `Status: complete`.

## Blocked by

None - can start immediately.
