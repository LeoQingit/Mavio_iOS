# ExternalDestination IPv6 Literal Hardening

Status: ready-for-agent

## What to build

Harden external URL validation so IPv6 literal hosts that are non-public, reserved, or special-purpose are rejected instead of being treated as safe public destinations.

## Acceptance criteria

- [ ] Multicast IPv6 literal hosts are rejected.
- [ ] Site-local IPv6 literal hosts are rejected.
- [ ] Documentation IPv6 literal hosts are rejected.
- [ ] Reserved IPv6 literal hosts selected in the regression tests are rejected.
- [ ] Existing loopback, link-local, ULA, and embedded private IPv4 protections continue to pass.
- [ ] Public canonical external targets continue to pass.

## Blocked by

None - can start immediately.
