Status: wontfix
Labels: network, auth, accepted-risk, policy

## Decision

Keep current transport/HTTP retry behavior for now. Do not add a heavier auth refresh state machine in the current runtime parity batch.

## Accepted risk

When auth service instability overlaps with retryable transport or HTTP status failures, a single protected business request can trigger proactive refresh more than once across retry attempts. This can amplify refresh traffic during backend instability.

Current rationale:

- iOS current behavior remains the fact standard for this batch.
- Android is aligned to avoid immediate session clearing on unknown refresh errors when an old token exists.
- The existing retry budget and request timeout still bound total work.
- A heavier per-request auth refresh memo/state machine is not justified without production evidence.

## Reopen criteria

- Production telemetry shows refresh traffic amplification during 429/503 or transient auth-service incidents.
- Backend asks clients to suppress duplicate refresh attempts per business request.
- A future auth state-machine refactor is approved for both iOS and Android.

## Out of scope

- URL/host/path/baseURL input-defense work.
- Production TLS pinning policy.
- HTTP retained-body policy.
