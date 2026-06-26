Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Centralize iOS sensitive and protocol-owned header policy so request preparation and network event logging use one shared source of truth. This is a drift-prevention refactor and should preserve current behavior.

## Acceptance criteria

- [x] Request preparation uses the shared policy for sensitive/protocol-owned header checks.
- [x] Event logging uses the same shared sensitive-header policy.
- [x] Existing behavior for `Authorization`, cookies, forwarding headers, `x-api-key`, and `x-goog-api-key` remains covered.
- [x] Swift tests pass without adding URL input validation behavior.

## Completion notes

Implemented in the network runtime hardening work and re-verified during the runtime parity follow-up. The corresponding submodule commits and parent gitlinks are recorded in git history.

## Blocked by

None - can start immediately.
