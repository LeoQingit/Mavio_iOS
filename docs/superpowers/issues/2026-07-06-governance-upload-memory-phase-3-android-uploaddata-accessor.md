## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: ready-for-agent
Label: implementation

Keep Android `NetworkTask.UploadData` public defensive copy semantics while letting internal transport code build the OkHttp request body without an extra public getter copy.

## Acceptance criteria

- [ ] Public `UploadData.data` still returns defensive copies.
- [ ] Caller mutation after `UploadData` construction does not affect sent upload bytes.
- [ ] OkHttp upload-data request body construction uses an internal accessor, not the public copying getter.
- [ ] Android `mavio-network` targeted tests pass.

## Blocked by

- `2026-07-06-governance-upload-memory-phase-2-android-endpoint-snapshots.md`
