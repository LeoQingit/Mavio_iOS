# Final Review Phase 3: iOS App Logger Sanitization

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Route app-level network log payloads through the central sanitized event description before OSLog interpolation.

## Acceptance criteria

- [x] `AppNetworkLogger` does not interpolate raw `diagnosticSummary` or raw `event.message`.
- [x] Existing redaction behavior for structured network observation events remains intact.
- [x] A focused source-audit test guards against regression.

## Completion notes

- iOS commit `c3049b7` routes app network logs through `String(describing: event)` and logs that sanitized text as a private OSLog payload.
- Focused `NetworkWiringTests/testAppNetworkLoggerUsesSanitizedObservationText` passed.
- `swift test --package-path Packages/MavioNetwork --filter NetworkObservationEvent` passed.

## Blocked by

None.
