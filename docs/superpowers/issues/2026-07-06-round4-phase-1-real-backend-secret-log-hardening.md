## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: complete
Label: complete

Make real-backend release gates fail closed when verification secrets are missing, and ensure Android diagnostic logcat artifacts are redacted before upload.

## Acceptance criteria

- [x] `MAVIO_RELEASE_GATE=1` rejects `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1` fallback in iOS shell runners.
- [x] Swift backend smoke config rejects default verification-code fallback in release gate.
- [x] Android real-backend configuration rejects default verification-code fallback in release gate.
- [x] Android instrumentation arguments reject default verification-code fallback in release gate.
- [x] Cross-platform Android logcat diagnostics are written through redaction.
- [x] Validators and focused real-backend tests pass.

## Completion notes

- Added release-gate probes to iOS CI validation for default verification-code fallback and log redaction of Bearer tokens and email-like values.
- Updated iOS shell runners and Swift backend smoke config to require explicit verification codes in release gate.
- Updated Android real-backend support and instrumentation host to reject default verification-code fallback in release gate.
- Updated Android CI validator to assert the instrumentation host fails before test execution when release gate attempts default fallback.
- Verified with `ruby Scripts/validate-network-ci-config.rb`, `swift test --package-path Tools/MavioBackendSmoke`, `./gradlew :mavio-network:test --tests '*RealBackend*'`, and `bash Scripts/validate-network-ci-config.sh`.

## Blocked by

None - can start immediately.
