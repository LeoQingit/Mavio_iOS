# Round 2 Phase 3: Upload Snapshot Parity and Cleanup

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-2-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-2.md`

## What to build

Make replay-safe upload-file snapshot behavior deterministic and aligned. Both platforms should reject a source file that changes during snapshot capture and should provide deterministic cleanup for stale replay snapshot files.

## Acceptance criteria

- [ ] iOS rejects upload-file sources that change while snapshotting.
- [ ] Android behavior remains equivalent and tested.
- [ ] Snapshot temp files use a predictable cleanup path.
- [ ] Focused iOS and Android upload replay tests pass.

## Blocked by

None - can start immediately.
