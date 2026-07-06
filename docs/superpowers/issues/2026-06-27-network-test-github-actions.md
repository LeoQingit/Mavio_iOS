# Network Test System: GitHub Actions Thin Wrappers

Status: ready-for-human-ci-configuration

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

## Verification notes

- Workflow YAML parses successfully with Ruby YAML.
- iOS jobs call `Scripts/run-network-unit-tests.sh` and `Scripts/run-network-coverage.sh` with `MAVIO_SKIP_ANDROID=1`.
- Android unit job is enabled when `vars.MAVIO_ANDROID_REPOSITORY` is configured.
- Manual real-backend workflow remains `workflow_dispatch` only and defaults device phases off.
- Private Android checkout requires `secrets.MAVIO_ANDROID_REPO_TOKEN`; public checkout can fall back to `github.token`.

## Blocked by

Repository configuration:

- Set `vars.MAVIO_ANDROID_REPOSITORY` for Android CI execution.
- Set `secrets.MAVIO_ANDROID_REPO_TOKEN` when the Android repository checkout is private.

Implementation is present; CI runtime requires those repository settings.

## Human execution commands

This local checkout has no GitHub remote configured, so an operator must supply the iOS repo slug explicitly:

```bash
gh variable set MAVIO_ANDROID_REPOSITORY --repo <ios-owner>/<ios-repo> --body '<android-owner>/<android-repo>'
gh secret set MAVIO_ANDROID_REPO_TOKEN --repo <ios-owner>/<ios-repo> --body '<read-only-android-repo-token>'
gh secret set MAVIO_TEST_VERIFICATION_CODE --repo <ios-owner>/<ios-repo> --body '<non-default-real-backend-verification-code>'
```

Android checkout refs are read from `.github/network-ci/android-ref.txt`, not from a mutable repository variable.

Then run:

```bash
gh workflow run network-unit.yml --repo <ios-owner>/<ios-repo>
gh workflow run network-real-backend.yml --repo <ios-owner>/<ios-repo>
```

The local default verification code must not be used for release-gate real-backend workflows.
