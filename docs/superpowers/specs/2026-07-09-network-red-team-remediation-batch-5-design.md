# Network Red-Team Remediation Batch 5 Design

## Goal

Close the latest P1/P2 findings without changing deferred URL/host/path/baseURL input-defense policy.

## Decisions

- Workflow validation must be structural, not name-presence based. The Android validator will require exact step order and unique step names, then validate each step's expected action or command.
- Auth invalidation is a generation-bound runtime state transition. No-token protected requests should report auth failure exactly once for an affected generation, then become idempotent while login-required is already true.
- App-facing invalidation should be explicit. Android shared production configuration must allow callers to install a handler instead of relying on an internal `UserCore` state that app UI cannot observe.
- Retry budget exhaustion must not silently bypass terminal auth invalidation for protected 401s unless a contract explicitly says so and tests prove it.
- CI/test gates should fail closed on the highest-risk bypasses that can be implemented locally. Remote branch protection remains a tracked external setting.

## Phases

1. P1 CI and shared-auth entry points.
2. Auth runtime parity and idempotency.
3. CI/test gate hardening.
4. Upload cleanup and documentation closeout.

## Testing

Use TDD vertical slices. Each bug gets a focused failing behavior test or validator probe first, then minimal implementation, then focused verification. Existing broad gates are used only after the changed slice is green.
