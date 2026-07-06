# HITL Upload Data Payload Limit Policy

Status: blocked-needs-human-api-decision
Label: ready-for-human

## What to decide

Decide whether public `uploadData` payloads need an explicit size limit, and if so define the shared limit and failure semantics for iOS and Android.

## Acceptance criteria

- [ ] Product/backend owners define the maximum in-memory upload payload size, or explicitly accept no framework-level limit.
- [ ] iOS and Android expose the same error category and message shape for rejected payloads.
- [ ] The policy distinguishes `uploadData` from file-backed uploads and replay snapshots.
- [ ] Shared fixture or mirrored tests cover the accepted behavior.
- [ ] Documentation states whether large uploads should use file-backed APIs.

## Blocked by

Human API/product decision.

