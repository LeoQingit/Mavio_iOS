## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: ready-for-agent
Label: implementation

Make current network-review governance docs and the iOS CI validator agree on the active cross-repo pin mechanism, current final verification evidence, open HITL backlog, and deferred URL input-defense status.

## Acceptance criteria

- [ ] `docs/network-review/README.md` points at the Round 4 and P2 follow-up final verification records.
- [ ] Current HITL backlog includes still-open GitHub/CI governance issues.
- [ ] Current review docs no longer present `MAVIO_ANDROID_REF` / `MAVIO_IOS_REF` as active pin guidance.
- [ ] `Scripts/validate-network-ci-config.rb` fails closed if stale active pin-variable guidance is reintroduced.
- [ ] Deferred URL input-defense issue blockers no longer say implementation can start immediately.
- [ ] Targeted completed phase issues have top-level `Status: complete` / `Label: complete`.

## Blocked by

None - can start immediately.
