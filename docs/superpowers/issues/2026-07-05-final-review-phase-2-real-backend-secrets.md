# Final Review Phase 2: Real-Backend Secret Handling

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Remove sensitive real-backend configuration from workflow-dispatch metadata and close temporary secret-file cleanup windows.

## Acceptance criteria

- [x] `network-real-backend.yml` no longer exposes `base_url` as a workflow dispatch input.
- [x] Real-backend base URL is read from `secrets.MAVIO_TEST_BASE_URL` with `vars.MAVIO_TEST_BASE_URL` fallback.
- [x] iOS real-backend verification-code temp file is registered for cleanup before the secret is written.
- [x] Android instrumentation secret handoff uses `chmod 600` locally and `umask 077` on-device.
- [x] iOS network CI validator enforces these workflow expectations.

## Completion notes

- iOS commit `f9da5be` removed the workflow-dispatch `base_url` input and reads the base URL from secret/variable configuration.
- `Scripts/validate-network-ci-config.rb`, `bash -n`, and `git diff --check` passed after the change.

## Blocked by

None.
