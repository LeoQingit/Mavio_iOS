# Real-backend Log Metadata Policy

Status: complete
Label: resolved

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Enforce the production/release-gate policy for real-backend artifacts that may expose local secret-file paths, app-private on-device paths, simulator paths, Android device IDs, serials, or UDID-like identifiers.

Existing hardening covers missing verification secret fail-closed behavior and Android logcat redaction for Bearer tokens and email-like values. The selected code policy is that uploaded phase logs must not retain raw cleanup marker IDs or paths; parent cleanup may parse raw markers transiently, then must redact them before tailing or artifact upload.

## Acceptance criteria

- [x] Local secret-file paths and app-private device paths are redacted from uploaded real-backend phase logs.
- [x] Android device IDs, serials, and iOS simulator identifiers are redacted from uploaded cleanup markers.
- [x] Validators include sentinel coverage for simulator IDs, Android serials, and secret-file paths in cleanup markers.
- [x] `docs/network-review/README.md` records the final policy and verification evidence.

## Verification

- `ruby Scripts/validate-network-ci-config.rb`
- The validator behavior probe parses raw child cleanup markers into parent-owned cleanup state, redacts the phase log in place, and asserts the log no longer contains raw simulator IDs, Android serials, or secret-file paths.
