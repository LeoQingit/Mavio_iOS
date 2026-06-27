# Network Test System: Local Unit Gate

Status: implemented; verified locally

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add a canonical local PR/unit test script at `Scripts/run-network-unit-tests.sh`. This script is the source of truth for regular network verification and must avoid real backend/device tests by default.

## Acceptance criteria

- [x] Script discovers the iOS repo from its own path.
- [x] Script defaults `MAVIO_ANDROID_REPO` to `/Users/leoqin/Developer/Mavio/mavio_android`.
- [x] Script writes per-phase logs under `.network-test-logs/unit/<timestamp>/`.
- [x] Script supports `MAVIO_SKIP_IOS=1` and `MAVIO_SKIP_ANDROID=1`.
- [x] Script runs iOS package tests for `Packages/MavioNetwork`.
- [x] Script runs a stable iOS app network wiring XCTest subset.
- [x] Script runs Android JVM tests for `:mavio-network` and `:mavio-app-networking`.
- [x] Script prints PASS/FAIL/SKIP summary with log paths.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-unit-tests.sh
MAVIO_SKIP_ANDROID=1 Scripts/run-network-unit-tests.sh
MAVIO_SKIP_IOS=1 Scripts/run-network-unit-tests.sh
```

## Verification notes

- `bash -n Scripts/run-network-unit-tests.sh` passes.
- `MAVIO_SKIP_ANDROID=1 MAVIO_TEST_TIMEOUT_SECONDS=180 Scripts/run-network-unit-tests.sh` passes iOS package tests and `MavioTests/NetworkWiringTests`.
- `env -u JAVA_HOME MAVIO_SKIP_IOS=1 MAVIO_TEST_TIMEOUT_SECONDS=600 Scripts/run-network-unit-tests.sh` passes Android JVM network tests after adding Homebrew `openjdk@17` discovery.

## Blocked by

None - can start immediately.
