# Bind iOS refresh commit authorization to its target session

Status: complete
Type: AFK
Priority: P1

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-network-runtime-audit-remediation-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-network-runtime-audit-remediation.md` Task 1

## What to build

Make an iOS refresh commit capability authorize one exact refresh result and one exact receiving auth-session object. Equal refresh IDs from independent sessions must not authorize a foreign commit, while a same-session commit that crossed the existing authorization boundary may still finish after close.

## Acceptance criteria

- [x] A closed session rejects a capability created for another session even when both refresh IDs are equal.
- [x] The foreign session's commit callback is not invoked.
- [x] The originating same-session close-authorized commit still succeeds exactly once.
- [x] The app-owned auth adapter validates the exact current coordinated session.
- [x] The legacy value-only SPI check remains source-compatible and fails closed.
- [x] Focused package and app tests pass.

## Blocked by

None.

## Resolution

Refresh commit authorization is bound to the exact coordinated session while the legacy value-only SPI remains source-compatible and fail-closed (`089ae55..57f4404`, root wiring `bf22b9d..894a3b8`).

## Verification

Nineteen focused package and app wiring tests passed, including foreign-session rejection, same-session close authorization, and exactly-once commit controls. Independent review was clean.
