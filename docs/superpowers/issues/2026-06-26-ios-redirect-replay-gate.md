Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Prevent iOS managed URL sessions from automatically following same-origin redirects for requests that are not replay-safe. Same-origin GET/plain requests should continue to follow redirects. POST, body, and upload requests should surface the original 3xx response instead of being silently replayed.

## Acceptance criteria

- [x] Same-origin GET redirect behavior remains unchanged.
- [x] Same-origin POST/body redirect is not automatically followed.
- [x] Redirect decision checks the source task/request, not only the redirected target URL.
- [x] Swift network tests cover the replay gate.

## Completion notes

Implemented in the network runtime hardening work and re-verified during the runtime parity follow-up. The corresponding submodule commits and parent gitlinks are recorded in git history.

## Blocked by

None - can start immediately.
