Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Make the iOS and Android `refreshTokenIfNeeded()` helpers close-safe. If `NetworkClient.close()` wins while auth token access is suspended, the helper must not return a credential.

## Acceptance criteria

- [ ] iOS has a deterministic test where auth token access blocks, `NetworkClient.close()` runs, and the helper fails instead of returning the token.
- [ ] Android has the same deterministic test and observable behavior.
- [ ] Both platforms re-check client openness after awaited token access and before returning the token.
- [ ] Existing refresh helper behavior remains unchanged when the client is still open.

## Blocked by

None - can start immediately.
