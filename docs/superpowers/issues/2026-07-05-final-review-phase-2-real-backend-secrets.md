# Final Review Phase 2: Real-Backend Secret Handling

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Remove sensitive real-backend configuration from workflow-dispatch metadata and close temporary secret-file cleanup windows.

## Acceptance criteria

- [ ] `network-real-backend.yml` no longer exposes `base_url` as a workflow dispatch input.
- [ ] Real-backend base URL is read from `secrets.MAVIO_TEST_BASE_URL` with `vars.MAVIO_TEST_BASE_URL` fallback.
- [ ] iOS real-backend verification-code temp file is registered for cleanup before the secret is written.
- [ ] Android instrumentation secret handoff uses `chmod 600` locally and `umask 077` on-device.
- [ ] iOS network CI validator enforces these workflow expectations.

## Blocked by

None.
