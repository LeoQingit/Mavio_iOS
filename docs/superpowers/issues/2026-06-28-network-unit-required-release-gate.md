# Network Unit Required Release Gate

Status: ready-for-human

## Parent

Review: 2026-06-28 Claude/Codex red-team network framework audit.

## What to build

Make the cross-platform network unit workflow a release-blocking gate instead of a best-effort signal. The current workflow exists, but Android execution is conditional on repository configuration and coverage is uploaded without an enforcement point. This slice should fail closed when required Android CI configuration is missing, document the required status checks, and collect evidence that the network gate blocks unsafe merges/releases.

## Acceptance criteria

- [x] The Android JVM network job cannot be silently skipped on protected release/mainline paths when Android parity is required.
- [x] The required GitHub repository variables/secrets and required status checks are documented in the issue completion notes or repo docs.
- [ ] Branch protection or release process configuration requires the iOS unit gate and Android JVM unit gate before merge/release.
- [ ] CI evidence shows the Android JVM network job ran successfully from the iOS workflow.
- [ ] CI evidence shows a missing Android repository configuration fails loudly or is explicitly blocked by the release process.

## Blocked by

- `docs/superpowers/issues/2026-06-27-android-ci-cross-repo-checkout-secrets.md`

## Verification

```bash
gh workflow run network-unit.yml
gh run list --workflow network-unit.yml --limit 5
```

## Partial completion notes

- `network-unit.yml` no longer skips the `Android JVM unit gate` job when `MAVIO_ANDROID_REPOSITORY` is missing.
- The Android job now runs a fail-closed configuration check and exits with a GitHub error annotation when `MAVIO_ANDROID_REPOSITORY` is unset.
- Required repository configuration:
  - Variable: `MAVIO_ANDROID_REPOSITORY`, set to the Android repository slug used by `actions/checkout`.
  - Secret: `MAVIO_ANDROID_REPO_TOKEN`, required when the Android repository is private or cannot be read by `github.token`; the token should be read-only for repository contents.
- Required branch protection/status checks:
  - `iOS unit gate`
  - `Android JVM unit gate`
- Still requires human/GitHub-admin follow-up:
  - Configure repository variable/secret as needed.
  - Add both required checks to protected release/mainline branch rules, or use an equivalent release ruleset/aggregate check if `pull_request.paths` filtering should remain scoped to network changes.
  - If the workflow itself is used as a global required check, remove or account for the `pull_request.paths` filter; otherwise non-network PRs may remain pending because GitHub does not create completed checks for path-filtered workflows that do not run.
  - Run `network-unit.yml` and capture successful Android JVM evidence.
  - Temporarily verify the missing-variable path fails loudly, or document why the repository rules make that path impossible.

## Local verification

- `ruby -e 'require "yaml"; YAML.load_file(".github/workflows/network-unit.yml"); puts "ok"'`
- `rg -n "MAVIO_ANDROID_REPOSITORY|if:" .github/workflows/network-unit.yml`
