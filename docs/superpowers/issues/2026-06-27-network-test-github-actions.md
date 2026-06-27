# Network Test System: GitHub Actions Thin Wrappers

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add GitHub Actions workflows that call the local scripts instead of reimplementing test behavior in YAML.

## Acceptance criteria

- [ ] `.github/workflows/network-unit.yml` runs on PRs touching network tests/scripts/workflow files.
- [ ] Unit workflow calls `Scripts/run-network-unit-tests.sh`.
- [ ] Coverage workflow path calls `Scripts/run-network-coverage.sh`.
- [ ] `.github/workflows/network-real-backend.yml` is manual-only via `workflow_dispatch`.
- [ ] Manual real-backend workflow passes `MAVIO_TEST_BASE_URL` and `MAVIO_TEST_VERIFICATION_CODE`.
- [ ] Real-backend workflow defaults device phases off unless explicitly requested.
- [ ] Workflows upload `.network-test-logs/**` artifacts.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby -e 'require "yaml"; Dir[".github/workflows/*.yml"].each { |f| YAML.load_file(f); puts f }'
```

## Blocked by

- `docs/superpowers/issues/2026-06-27-network-test-local-unit-gate.md`
- `docs/superpowers/issues/2026-06-27-network-test-coverage-artifacts.md`
