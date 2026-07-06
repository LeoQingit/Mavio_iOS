## What to build

Move iOS replay-safe upload-file snapshot work off the caller executor and make cancellation observable before upload starts.

## Acceptance criteria

- [ ] Snapshot creation is async from `EndpointPipeline.send`.
- [ ] Expensive copy/hash work does not run inline on a caller's main actor executor.
- [ ] Cancellation before upload starts stops snapshot/upload work and surfaces cancellation.
- [ ] Existing upload-file mutation guard behavior remains intact.

## Blocked by

- `2026-07-06-round2-phase-1-upload-snapshot-bounds.md`
