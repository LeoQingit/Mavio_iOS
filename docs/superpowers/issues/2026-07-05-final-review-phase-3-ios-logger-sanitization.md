# Final Review Phase 3: iOS App Logger Sanitization

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Route app-level network log payloads through the central sanitized event description before OSLog interpolation.

## Acceptance criteria

- [ ] `AppNetworkLogger` does not interpolate raw `diagnosticSummary` or raw `event.message`.
- [ ] Existing redaction behavior for structured network observation events remains intact.
- [ ] A focused source-audit test guards against regression.

## Blocked by

None.
