# iOS Upload Session Inherits Parent Configuration

Status: in-progress

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, T1.

Spec: `docs/superpowers/specs/2026-06-30-ios-upload-session-inherits-parent-configuration-design.md`

Plan: `docs/superpowers/plans/2026-06-30-ios-upload-session-inherits-parent-configuration.md`

## What to build

Make iOS per-upload URLSession instances inherit the parent managed session's runtime policy while still applying the upload timeout profile selected by the endpoint.

## Acceptance criteria

- [ ] Dedicated upload sessions preserve parent URL protocol classes.
- [ ] Dedicated upload sessions preserve parent connectivity, cellular, expensive, constrained, TLS, cache, cookie, and service-type policy.
- [ ] Dedicated upload sessions still apply the upload profile request/resource timeouts.
- [ ] Dedicated upload sessions are still invalidated with `finishTasksAndInvalidate()`.
- [ ] Focused iOS package tests pass.

## Blocked by

None - can start immediately.
