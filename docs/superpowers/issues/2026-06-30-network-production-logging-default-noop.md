# Network Production Logging Default Noop

Status: ready-for-agent

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, SEC-F01.

Spec: `docs/superpowers/specs/2026-06-30-network-production-logging-default-noop-design.md`

Plan: `docs/superpowers/plans/2026-06-30-network-production-logging-default-noop.md`

## What to build

Keep production network logging opt-in. Default framework and app wiring must not emit request metadata to stderr, OSLog, or other process logs unless a caller explicitly supplies a logger/sink.

## Acceptance criteria

- [ ] Android `AppNetworkLogger()` does not write to `System.err` by default.
- [ ] Android explicit `AppNetworkLogger(sink)` still emits sanitized event strings to the supplied sink.
- [ ] Android app dependency factories continue to default to `NoopNetworkLogger`.
- [ ] Source audit prevents `System.err.println` from returning as the default network logger sink.
- [ ] iOS default app dependencies remain `NoopNetworkLogger`; explicit `AppNetworkLogger` remains opt-in.
- [ ] Focused Android app-networking tests pass.

## Blocked by

None.
