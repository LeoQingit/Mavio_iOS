# Network Test System: Coverage Artifacts

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add `Scripts/run-network-coverage.sh` and any minimal Gradle wiring needed to produce iOS and Android coverage/test artifacts. This phase must not introduce coverage thresholds.

## Acceptance criteria

- [ ] Script writes artifacts under `.network-test-logs/coverage/<timestamp>/`.
- [ ] iOS package tests run with Swift coverage enabled.
- [ ] iOS app/network XCTest produces an `.xcresult`.
- [ ] `xcrun xccov view --report` output is captured when available.
- [ ] Android JVM coverage or test reports are copied into the artifact directory.
- [ ] Coverage failures are diagnostic, not threshold-based.
- [ ] Script supports `MAVIO_SKIP_IOS=1` and `MAVIO_SKIP_ANDROID=1`.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-coverage.sh
MAVIO_SKIP_ANDROID=1 Scripts/run-network-coverage.sh
MAVIO_SKIP_IOS=1 Scripts/run-network-coverage.sh
```

## Blocked by

None - can start immediately.
