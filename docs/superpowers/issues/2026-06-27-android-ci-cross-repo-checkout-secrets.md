# Android CI Cross-Repo Checkout Secrets

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Configure GitHub repository variables/secrets so iOS CI workflows can checkout and test the Android repository.

## Acceptance criteria

- [ ] `MAVIO_ANDROID_REPOSITORY` repository variable is configured.
- [ ] `MAVIO_ANDROID_REPO_TOKEN` secret is configured if Android repo is private.
- [ ] Android unit job runs on CI with JDK 17.
- [ ] Manual real-backend workflow can find the Android repo checkout.

## Verification

```bash
gh workflow run network-unit.yml
gh workflow run network-real-backend.yml -f run_device_tests=false
```
