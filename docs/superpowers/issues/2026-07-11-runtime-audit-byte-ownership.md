# Internal Byte Ownership Without Repeated Copies

Status: complete
Type: AFK

## What to build

Retain defensive copies at Android public mutable-byte boundaries while transferring framework-owned request and response arrays through internal transport and decoder paths without repeated full copies. Keep iOS Data COW and document unsafe external aliasing.

## Acceptance criteria

- [x] Collected Android response bytes preserve identity through the production pipeline and raw decoder.
- [x] Public response construction/getters remain defensively isolated from caller mutation.
- [x] Android `RequestBody.Data` copies at construction and no longer copies at each preparation/transport layer.
- [x] JSON/Form framework-owned encodings move without redundant copies.
- [x] iOS ordinary Data mutation is isolated; `bytesNoCopy` immutability is documented without a runtime deep copy.

## Blocked by

- `2026-07-11-runtime-audit-deadline-snapshot-timeout.md`
