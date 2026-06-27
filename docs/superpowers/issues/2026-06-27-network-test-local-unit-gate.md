# Network Test System: Local Unit Gate

Status: implemented; Android local verification blocked by missing JDK 17

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add a canonical local PR/unit test script at `Scripts/run-network-unit-tests.sh`. This script is the source of truth for regular network verification and must avoid real backend/device tests by default.

## Acceptance criteria

- [ ] Script discovers the iOS repo from its own path.
- [ ] Script defaults `MAVIO_ANDROID_REPO` to `/Users/leoqin/Developer/Mavio/mavio_android`.
- [ ] Script writes per-phase logs under `.network-test-logs/unit/<timestamp>/`.
- [ ] Script supports `MAVIO_SKIP_IOS=1` and `MAVIO_SKIP_ANDROID=1`.
- [ ] Script runs iOS package tests for `Packages/MavioNetwork`.
- [ ] Script runs a stable iOS app network wiring XCTest subset.
- [ ] Script runs Android JVM tests for `:mavio-network` and `:mavio-app-networking`.
- [ ] Script prints PASS/FAIL/SKIP summary with log paths.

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
- `MAVIO_SKIP_IOS=1 MAVIO_TEST_TIMEOUT_SECONDS=120 Scripts/run-network-unit-tests.sh` reaches Android preflight and fails with `missing JDK 17`, confirming the local blocker is toolchain setup rather than script dispatch.

## Blocked by

None - can start immediately.
