# Auth Replay vs Transport Retry Split

Status: ready-for-agent

## What to build

Separate auth replay policy from transport retry policy so a non-idempotent endpoint can opt into 401 replay without also opting into automatic retry after ambiguous transport failures.

## Acceptance criteria

- [ ] Existing auth replay behavior remains available through the replay policy.
- [ ] Default transport retry is limited to automatic GET/plain requests.
- [ ] `.replaySafe` POST/upload endpoints do not retry transient transport failures by default.
- [ ] An explicit transport retry policy can enable retry where a call site has an idempotency guarantee.
- [ ] Existing retry and auth tests are updated for the split semantics.

## Blocked by

None - can start immediately.
