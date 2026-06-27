# Network Close Stress Determinism

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Harden close/cancel/stress tests so they rely on deterministic synchronization rather than scheduler timing.

## Acceptance criteria

- [ ] iOS close/cancel stress tests use explicit gates or expectations.
- [ ] Android close/cancel stress tests avoid timing sleeps and uncontrolled dispatcher races where possible.
- [ ] Affected tests pass multiple consecutive runs.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
for i in 1 2 3; do swift test --package-path Packages/MavioNetwork --filter Close; done
cd /Users/leoqin/Developer/Mavio/mavio_android
for i in 1 2 3; do ./gradlew :mavio-network:test --tests '*Close*'; done
```
