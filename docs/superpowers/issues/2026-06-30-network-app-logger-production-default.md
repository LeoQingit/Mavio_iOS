# Network App Logger Production Default

Status: in-progress

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, SEC-F01.

Spec: `docs/superpowers/specs/2026-06-30-network-app-logger-production-default-design.md`

Plan: `docs/superpowers/plans/2026-06-30-network-app-logger-production-default.md`

## What to build

Make app-level network client assembly silent by default in production-style dependencies while keeping explicit logger injection available for debugging and tests.

## Acceptance criteria

- [ ] iOS app `MavioAPIClient.Dependencies()` defaults to `NoopNetworkLogger`.
- [ ] iOS explicit `AppNetworkLogger` injection still reaches produced clients and refresh clients.
- [ ] Android app `MavioAPIClient.Dependencies.production/static/placeholderForTesting` default to `NoopNetworkLogger`.
- [ ] Android explicit `AppNetworkLogger` injection still reaches produced clients and auth refresh client assembly.
- [ ] Core package defaults remain unchanged and continue to default to `NoopNetworkLogger`.
- [ ] Focused iOS and Android tests pass.

## Blocked by

None - can start immediately.
