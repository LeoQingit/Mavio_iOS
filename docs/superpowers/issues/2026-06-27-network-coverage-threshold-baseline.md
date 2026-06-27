# Network Coverage Threshold Baseline

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

After several CI coverage artifacts exist, establish explicit baseline thresholds for network modules.

## Acceptance criteria

- [ ] iOS package/app coverage artifacts are available from CI.
- [ ] Android JVM coverage or test report artifacts are available from CI.
- [ ] Baseline is chosen from observed artifacts, not guessed.
- [ ] Threshold failures are introduced only after baseline agreement.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
Scripts/run-network-coverage.sh
```
