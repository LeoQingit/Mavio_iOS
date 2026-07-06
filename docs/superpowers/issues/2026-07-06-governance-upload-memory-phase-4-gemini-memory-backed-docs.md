## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: ready-for-agent
Label: implementation

Document and test that Gemini memory-backed upload overloads are intended for small payloads, while file-backed overloads are preferred for large uploads. Do not add a hard payload cap in this slice.

## Acceptance criteria

- [ ] Android `ByteArray` Gemini upload overload has source documentation saying memory-backed small-payload API and large uploads should prefer file-backed overload.
- [ ] iOS `Data` Gemini upload overload has equivalent source documentation.
- [ ] Android and iOS tests guard that this wording remains present.
- [ ] The upload-data payload limit HITL issue records the current no-hard-cap decision.
- [ ] Android app-networking and iOS NetworkWiring targeted tests pass.

## Blocked by

- `2026-07-06-governance-upload-memory-phase-3-android-uploaddata-accessor.md`
