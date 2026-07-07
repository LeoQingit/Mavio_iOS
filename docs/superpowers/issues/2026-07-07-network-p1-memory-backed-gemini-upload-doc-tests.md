Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Document and test the approved policy that Gemini memory-backed upload overloads are small-payload APIs. Do not add a hard cap in this slice.

## Acceptance criteria

- [ ] iOS source tests require the `Data` overload documentation to direct large uploads to the file-backed overload.
- [ ] Android source tests require the `ByteArray` overload documentation to direct large uploads to the file-backed overload.
- [ ] No global `NetworkTask.UploadData` limit is added.
- [ ] No Gemini memory-backed hard cap is added in this batch.

## Blocked by

None - can start immediately.
