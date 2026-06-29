# Auth Replay vs Transport Retry Split

Status: closed

## What to build

Separate auth replay policy from transport retry policy so a non-idempotent endpoint can opt into 401 replay without also opting into automatic retry after ambiguous transport failures.

## Acceptance criteria

- [x] Existing auth replay behavior remains available through the replay policy.
- [x] Default transport retry is limited to automatic GET/plain requests.
- [x] `.replaySafe` POST/upload endpoints do not retry transient transport failures by default.
- [x] An explicit transport retry policy can enable retry where a call site has an idempotency guarantee.
- [x] Existing retry and auth tests are updated for the split semantics.

## Resolution

Closed after verifying the auth replay and transport retry policies are split in committed code.

Evidence:

- `EndpointReplayPolicy` and `EndpointTransportRetryPolicy` are separate endpoint fields.
- `EndpointReplayRules` keeps 401/auth replay semantics available through `.replaySafe`.
- `TransportRetryPolicy` limits default `.automatic` retry to GET/plain and requires explicit `.retryTransientFailures` plus replay eligibility for non-default retry.
- Existing POST/body tests covered replay-safe default no-retry and explicit retry.
- Added package commit `2106fe3` to cover the missing replay-safe `uploadData` default no-retry case.
- Shared retry/idempotency fixture covers explicit replay-safe upload retry.

Verified on 2026-06-29:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests|EndpointAuthPolicyTests|RetryIdempotencyContractFixtureTests'
```

Result: 234 tests, 0 failures.

## Blocked by

None - can start immediately.
