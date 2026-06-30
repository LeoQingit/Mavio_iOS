# Network HTTP Status Retry-After Backoff

Status: ready-for-agent

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, F1.

Spec: `docs/superpowers/specs/2026-06-30-network-http-status-retry-after-backoff-design.md`

Plan: `docs/superpowers/plans/2026-06-30-network-http-status-retry-after-backoff.md`

## What to build

Make both iOS and Android retry replay-safe HTTP `429` and `503` responses with bounded server-directed backoff while preserving one shared retry budget, existing replay-safety gates, and zero new public API.

## Acceptance criteria

- [ ] HTTP `429` and `503` can retry before terminal HTTP failure when the endpoint is replay-safe.
- [ ] GET/plain endpoints retry automatically; POST/body/upload endpoints require existing replay-safe and retry policy gates.
- [ ] `transportRetryPolicy.disabled` disables HTTP status retry.
- [ ] HTTP status retry shares the same total three-attempt budget as transient transport retry.
- [ ] `Retry-After` supports delta-seconds and HTTP-date formats.
- [ ] Invalid, negative, or over-budget `Retry-After` values fall back or fail according to the design.
- [ ] Retry sleep is cancellable on both platforms.
- [ ] A shared contract fixture covers status/method/replay policy, Retry-After parsing, and budget behavior.
- [ ] Focused iOS and Android tests pass.

## Blocked by

None - can start immediately.
