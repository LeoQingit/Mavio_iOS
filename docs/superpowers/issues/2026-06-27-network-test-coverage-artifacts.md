# Network Test System: Coverage Artifacts

Status: implemented; verified locally

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add `Scripts/run-network-coverage.sh` and any minimal Gradle wiring needed to produce iOS and Android coverage/test artifacts. This phase must not introduce coverage thresholds.

## Acceptance criteria

- [x] Script writes artifacts under `.network-test-logs/coverage/<timestamp>/`.
- [x] iOS package tests run with Swift coverage enabled.
- [x] iOS app/network XCTest produces an `.xcresult`.
- [x] `xcrun xccov view --report` output is captured when available.
- [x] Android JVM coverage or test reports are copied into the artifact directory.
- [x] Coverage failures are diagnostic, not threshold-based.
- [x] Script supports `MAVIO_SKIP_IOS=1` and `MAVIO_SKIP_ANDROID=1`.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-coverage.sh
MAVIO_SKIP_ANDROID=1 Scripts/run-network-coverage.sh
MAVIO_SKIP_IOS=1 Scripts/run-network-coverage.sh
```

## Verification notes

- `bash -n Scripts/run-network-coverage.sh` passes.
- `MAVIO_SKIP_ANDROID=1 MAVIO_TEST_TIMEOUT_SECONDS=300 Scripts/run-network-coverage.sh` passes iOS package coverage and iOS app `xccov` coverage.
- `env -u JAVA_HOME MAVIO_SKIP_IOS=1 MAVIO_TEST_TIMEOUT_SECONDS=600 Scripts/run-network-coverage.sh` passes Android JVM report collection after adding Homebrew `openjdk@17` discovery.

## Blocked by

None - can start immediately.
