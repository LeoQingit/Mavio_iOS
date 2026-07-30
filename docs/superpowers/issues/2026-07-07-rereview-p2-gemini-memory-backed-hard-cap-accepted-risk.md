Status: wontfix

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

Record the accepted risk that Gemini memory-backed `Data` / `ByteArray` upload overloads do not get a hard cap in this batch.

## Acceptance criteria

- [x] The current decision remains: memory-backed Gemini upload overloads are documented small-payload APIs.
- [x] Large uploads should use file-backed overloads.
- [x] No global `NetworkTask.UploadData` cap is added in this batch.
- [x] No Gemini endpoint-level hard cap is added in this batch.

## Blocked by

No implementation planned unless production telemetry or product requirements change.
