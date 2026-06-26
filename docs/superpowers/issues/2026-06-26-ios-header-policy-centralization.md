Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Centralize iOS sensitive and protocol-owned header policy so request preparation and network event logging use one shared source of truth. This is a drift-prevention refactor and should preserve current behavior.

## Acceptance criteria

- [ ] Request preparation uses the shared policy for sensitive/protocol-owned header checks.
- [ ] Event logging uses the same shared sensitive-header policy.
- [ ] Existing behavior for `Authorization`, cookies, forwarding headers, `x-api-key`, and `x-goog-api-key` remains covered.
- [ ] Swift tests pass without adding URL input validation behavior.

## Blocked by

None - can start immediately.
