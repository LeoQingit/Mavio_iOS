# Android CI Cross-Repo Checkout Secrets

Status: ready-for-human

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Configure GitHub repository variables/secrets so iOS CI workflows can checkout and test the Android repository.

## Acceptance criteria

- [ ] `MAVIO_ANDROID_REPOSITORY` repository variable is configured.
- [ ] `MAVIO_ANDROID_REF` repository variable is configured to a full 40-character Android commit SHA.
- [ ] `MAVIO_ANDROID_REPO_TOKEN` secret is configured if Android repo is private.
- [ ] Android unit job runs on CI with JDK 17.
- [ ] Manual real-backend workflow can find the Android repo checkout.
- [x] iOS workflows fail closed when `MAVIO_ANDROID_REPOSITORY` or `MAVIO_ANDROID_REF` is missing.
- [x] iOS workflows checkout Android through `ref: ${{ vars.MAVIO_ANDROID_REF }}` instead of a floating default branch.
- [x] Android CI phases receive `MAVIO_NETWORK_CONTRACT_FIXTURES` explicitly.

## Verification

```bash
gh workflow run network-unit.yml
gh workflow run network-real-backend.yml -f run_device_tests=false
```

## Local completion notes

- `network-unit.yml` validates both Android repository variables before checkout and requires `MAVIO_ANDROID_REF` to match `^[0-9a-fA-F]{40}$`.
- `network-real-backend.yml` now also validates Android repository variables before checkout and no longer skips Android when configuration is missing.
- `Scripts/validate-network-ci-config.rb` is wired into the `Network CI config gate` job so future workflow changes cannot silently remove the pinned Android checkout or fixture path.

## Human/GitHub-admin follow-up

- Configure repository variable `MAVIO_ANDROID_REPOSITORY`.
- Configure repository variable `MAVIO_ANDROID_REF` to the reviewed Android commit SHA for the release/test train.
- Configure read-only `MAVIO_ANDROID_REPO_TOKEN` if the Android repository is private or cannot be read by `github.token`.
