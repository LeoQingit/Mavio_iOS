# Lock Session Epoch Semantics In Shared Contract Gates

Status: ready-for-agent
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 6

## What to build

Publish one byte-identical shared session-epoch fixture and make both platforms consume every required decision case. Register the runtime tests in existing required-test, checksum, mirror, and coverage gates so the behavior cannot silently disappear or drift.

## Acceptance criteria

- [ ] Shared cases cover retry, 401 replay, proactive fallback, same-epoch refresh, cancellation, stale delivery, transitions, lease cleanup, sign-out races, stale gates, and refresh lifecycle cleanup.
- [ ] Fixture consumers use fixed scenario enums rather than a generic event interpreter.
- [ ] Canonical and Android fixture copies and checksum manifests match byte-for-byte.
- [ ] Existing iOS and Android required-test/coverage gates include the epoch behavior tests.
- [ ] Full unit, check, mirror, and iOS TSan commands pass without skipped epoch tests.

## Blocked by

- `2026-07-10-retired-session-sign-out.md`
