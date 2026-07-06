# HITL Unpinned External HTTPS API Policy

Status: blocked-needs-human-api-decision
Label: ready-for-human

## What to decide

Decide the public API naming, deprecation, and migration policy for constructors or endpoint paths that allow unpinned external HTTPS destinations.

## Acceptance criteria

- [ ] Product/security owners decide whether unpinned external HTTPS remains supported.
- [ ] If supported, the API name makes the weaker trust model explicit.
- [ ] If deprecated, the migration path and timeline are documented for iOS and Android.
- [ ] Shared contract docs describe the parity expectation.
- [ ] Tests cover the final allowed/blocked API paths without changing the deferred URL/host/path/baseURL hardening scope.

## Blocked by

Human API and security decision.

