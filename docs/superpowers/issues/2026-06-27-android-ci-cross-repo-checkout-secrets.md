# Android CI Cross-Repo Checkout Secrets

Status: ready-for-human

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Configure GitHub repository variables/secrets so iOS CI workflows can checkout and test the Android repository.

## Acceptance criteria

- [ ] `MAVIO_ANDROID_REPOSITORY` repository variable is configured.
- [x] `.github/network-ci/android-ref.txt` is kept at the reviewed Android commit SHA.
- [ ] `MAVIO_ANDROID_REPO_TOKEN` secret is configured if Android repo is private.
- [ ] Android unit job runs on CI with JDK 17.
- [ ] Manual real-backend workflow can find the Android repo checkout.
- [x] iOS workflows fail closed when `MAVIO_ANDROID_REPOSITORY` or `.github/network-ci/android-ref.txt` is missing or invalid.
- [x] iOS workflows checkout Android through `ref: ${{ steps.android_pin.outputs.android_ref }}` instead of a floating default branch.
- [x] iOS workflows checkout Android submodules recursively so `mavio-network` is populated in CI.
- [x] Android CI phases receive `MAVIO_NETWORK_CONTRACT_FIXTURES` explicitly.

## Verification

```bash
gh workflow run network-unit.yml
gh workflow run network-real-backend.yml -f run_device_tests=false
```

## Local completion notes

- `network-unit.yml` validates `MAVIO_ANDROID_REPOSITORY` and `.github/network-ci/android-ref.txt` before checkout, and requires the file to contain one full 40-character SHA.
- `network-real-backend.yml` now also validates Android repository variables before checkout and no longer skips Android when configuration is missing.
- Android checkout steps use `submodules: recursive`; `Scripts/validate-network-ci-config.rb` guards this so future workflow changes cannot silently leave the nested `mavio-network` gitlink unpopulated.
- `Scripts/validate-network-ci-config.rb` is wired into the `Network CI config gate` job so future workflow changes cannot silently remove the pinned Android checkout or fixture path.

## Human/GitHub-admin follow-up

- Configure repository variable `MAVIO_ANDROID_REPOSITORY`.
- Update `.github/network-ci/android-ref.txt` to the reviewed Android commit SHA for the release/test train.
- Configure read-only `MAVIO_ANDROID_REPO_TOKEN` if the Android repository is private or cannot be read by `github.token`.

## Current configuration values

The current Android checkout pin is read from `.github/network-ci/android-ref.txt`. Advance that file only after the Android commit is pushed:

```bash
gh variable set MAVIO_ANDROID_REPOSITORY --repo <ios-owner>/<ios-repo> --body '<android-owner>/<android-repo>'
gh secret set MAVIO_ANDROID_REPO_TOKEN --repo <ios-owner>/<ios-repo> --body '<read-only-android-repo-token>'
```

Do not replace `.github/network-ci/android-ref.txt` with branch names; the workflows intentionally require a full 40-character SHA.
