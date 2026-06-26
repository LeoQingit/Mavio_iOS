Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Prevent iOS managed URL sessions from automatically following same-origin redirects for requests that are not replay-safe. Same-origin GET/plain requests should continue to follow redirects. POST, body, and upload requests should surface the original 3xx response instead of being silently replayed.

## Acceptance criteria

- [ ] Same-origin GET redirect behavior remains unchanged.
- [ ] Same-origin POST/body redirect is not automatically followed.
- [ ] Redirect decision checks the source task/request, not only the redirected target URL.
- [ ] Swift network tests cover the replay gate.

## Blocked by

None - can start immediately.
