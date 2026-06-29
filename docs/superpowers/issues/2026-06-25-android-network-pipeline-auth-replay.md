# Android Network Pipeline Auth Replay

Status: superseded-by-implemented-port

## What to build

Implement `NetworkClient.send`, endpoint pipeline orchestration, transport retry policy, token refresh single-flight, proactive refresh, 401 replay, failure classification, and retry budget separation. This slice should make core network requests behave like the current iOS framework end to end.

## Acceptance criteria

- [ ] Mavio refreshable endpoints attempt proactive refresh when the token is missing or nearly expired.
- [ ] Token refresh calls are single-flight across concurrent callers.
- [ ] Refresh failure notification semantics match current iOS behavior.
- [ ] 401 refresh replay is limited by endpoint replay rules.
- [ ] Auth replay attempts and transport retry attempts are counted separately.
- [ ] Auth replay resets the transport retry attempt budget to match iOS.
- [ ] Transient transport errors retry only when endpoint replay rules allow it.
- [ ] HTTP 429, HTTP 503, and `Retry-After` do not retry by default.
- [ ] Cancellation propagates without being mapped to a network failure.
- [ ] Focused pipeline, retry, auth coordinator, and 401 replay tests pass.

## Blocked by

- `docs/superpowers/issues/2026-06-25-android-network-okhttp-transport.md`

## Superseded

This was an initial Android port slice. Android `NetworkClient.send`, auth refresh single-flight, 401 replay, retry-budget separation, transport retry, and cancellation semantics have since been implemented and reviewed through later parity and strict-review issues. Retain this file as original slice history.
