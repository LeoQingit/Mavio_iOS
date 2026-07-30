# ExternalDestination IPv6 Literal Hardening

Status: deferred-by-user-url-input-defense

## What to build

Harden external URL validation so IPv6 literal hosts that are non-public, reserved, or special-purpose are rejected instead of being treated as safe public destinations.

## Scope note

2026-06-29 update: Maintainer explicitly deferred URL/host/path/baseURL input-defense runtime changes while prioritizing framework runtime behavior and iOS/Android network alignment work. External destination literal-host hardening remains tracked here, but implementation is intentionally skipped in the current batch.

## Acceptance criteria

- [ ] Multicast IPv6 literal hosts are rejected.
- [ ] Site-local IPv6 literal hosts are rejected.
- [ ] Documentation IPv6 literal hosts are rejected.
- [ ] Reserved IPv6 literal hosts selected in the regression tests are rejected.
- [ ] Existing loopback, link-local, ULA, and embedded private IPv4 protections continue to pass.
- [ ] Public canonical external targets continue to pass.

## Blocked by

- `2026-06-28-network-deferred-url-input-defense-backlog.md`
