# Internal Byte Ownership Without Repeated Copies

Status: ready-for-agent
Type: AFK

## What to build

Retain defensive copies at Android public mutable-byte boundaries while transferring framework-owned request and response arrays through internal transport and decoder paths without repeated full copies. Keep iOS Data COW and document unsafe external aliasing.

## Acceptance criteria

- [ ] Collected Android response bytes preserve identity through the production pipeline and raw decoder.
- [ ] Public response construction/getters remain defensively isolated from caller mutation.
- [ ] Android `RequestBody.Data` copies at construction and no longer copies at each preparation/transport layer.
- [ ] JSON/Form framework-owned encodings move without redundant copies.
- [ ] iOS ordinary Data mutation is isolated; `bytesNoCopy` immutability is documented without a runtime deep copy.

## Blocked by

- `2026-07-11-runtime-audit-deadline-snapshot-timeout.md`
