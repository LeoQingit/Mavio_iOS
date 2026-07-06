## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: ready
Label: ready-for-afk

Make real-backend release gates fail closed when verification secrets are missing, and ensure Android diagnostic logcat artifacts are redacted before upload.

## Acceptance criteria

- [ ] `MAVIO_RELEASE_GATE=1` rejects `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1` fallback in iOS shell runners.
- [ ] Swift backend smoke config rejects default verification-code fallback in release gate.
- [ ] Android real-backend configuration rejects default verification-code fallback in release gate.
- [ ] Android instrumentation arguments reject default verification-code fallback in release gate.
- [ ] Cross-platform Android logcat diagnostics are written through redaction.
- [ ] Validators and focused real-backend tests pass.

## Blocked by

None - can start immediately.
