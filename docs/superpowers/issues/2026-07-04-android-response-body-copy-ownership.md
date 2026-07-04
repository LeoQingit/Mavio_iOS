# Android Response Body Copy Ownership

Status: ready-for-human-api-decision

## What to build

Reduce Android response body peak memory by redesigning internal response body ownership so collected bytes are copied only at public mutable `ByteArray` boundaries.

## Acceptance criteria

- [ ] Internal transport/pipeline code avoids redundant full-body copies for successful JSON decoding.
- [ ] Public `ByteArray` response APIs remain defensive against caller mutation.
- [ ] `ResponseBodyLimit.Unlimited` is covered by an explicit memory-risk test or benchmark.
- [ ] iOS/Android raw response semantics remain documented and intentionally aligned or documented as divergent.

## Blocked by

Requires API/architecture decision because it touches internal ownership boundaries and public mutable response behavior.
