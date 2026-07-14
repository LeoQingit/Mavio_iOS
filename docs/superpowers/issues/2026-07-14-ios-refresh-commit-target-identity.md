# Bind iOS refresh commit authorization to its target session

Status: ready-for-agent
Type: AFK
Priority: P1

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 1

## What to build

Make an iOS refresh commit capability authorize one exact refresh result and one exact receiving auth-session object. Equal refresh IDs from independent sessions must not authorize a foreign commit, while a same-session commit that crossed the existing authorization boundary may still finish after close.

## Acceptance criteria

- [ ] A closed session rejects a capability created for another session even when both refresh IDs are equal.
- [ ] The foreign session's commit callback is not invoked.
- [ ] The originating same-session close-authorized commit still succeeds exactly once.
- [ ] The app-owned auth adapter validates the exact current coordinated session.
- [ ] The legacy value-only SPI check remains source-compatible and fails closed.
- [ ] Focused package and app tests pass.

## Blocked by

None - can start immediately.

