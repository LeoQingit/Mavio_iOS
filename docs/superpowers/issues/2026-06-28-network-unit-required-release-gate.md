# Network Unit Required Release Gate

Status: ready-for-human

## Parent

Review: 2026-06-28 Claude/Codex red-team network framework audit.

## What to build

Make the cross-platform network unit workflow a release-blocking gate instead of a best-effort signal. The current workflow exists, but Android execution is conditional on repository configuration and coverage is uploaded without an enforcement point. This slice should fail closed when required Android CI configuration is missing, document the required status checks, and collect evidence that the network gate blocks unsafe merges/releases.

## Acceptance criteria

- [x] The Android JVM network job cannot be silently skipped on protected release/mainline paths when Android parity is required.
- [x] The required GitHub repository variables/secrets and required status checks are documented in the issue completion notes or repo docs.
- [ ] Branch protection or release process configuration requires the Network CI config gate, iOS unit gate, iOS coverage artifacts, and Android JVM unit gate before merge/release.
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

- `network-unit.yml` no longer skips the `Android JVM unit gate` job when Android CI configuration is missing.
- The Android job now runs a fail-closed configuration check and exits with a GitHub error annotation when `MAVIO_ANDROID_REPOSITORY` is unset, `.github/network-ci/android-ref.txt` is missing, or the Android ref file does not contain one full 40-character SHA.
- `network-real-backend.yml` uses the same fail-closed Android repository validation and no longer sets `MAVIO_SKIP_ANDROID` based on missing repository configuration.
- `Scripts/validate-network-ci-config.rb` is wired as `Network CI config gate` and guards the workflow contract locally and in CI.
- Both Android workflow paths pass `MAVIO_NETWORK_CONTRACT_FIXTURES=${{ github.workspace }}/mavio_ios/NetworkContractFixtures` explicitly.
- `network-unit.yml` now runs on every pull request instead of using `pull_request.paths`, so required checks are created consistently.
- Required repository configuration:
  - Variable: `MAVIO_ANDROID_REPOSITORY`, set to the Android repository slug used by `actions/checkout`.
  - File: `.github/network-ci/android-ref.txt`, set to the exact Android commit SHA used by `actions/checkout`.
  - Secret: `MAVIO_ANDROID_REPO_TOKEN`, required when the Android repository is private or cannot be read by `github.token`; the token should be read-only for repository contents.
- Required branch protection/status checks:
  - `Network Unit Tests / Network CI config gate`
  - `Network Unit Tests / iOS unit gate`
  - `Network Unit Tests / iOS coverage artifacts`
  - `Network Unit Tests / Android JVM unit gate`
- Manual release/pre-merge verification:
  - `Network Real Backend Tests / Cross-platform real backend` remains `workflow_dispatch` and should be treated as a manual release gate unless it is changed to run reliably on pull requests.
- Still requires human/GitHub-admin follow-up:
  - Configure repository variables/secrets as needed.
  - Add all required checks to protected release/mainline branch rules, or use an equivalent release ruleset/aggregate check.
  - Run `network-unit.yml` and capture successful Android JVM evidence.
  - Temporarily verify the missing-variable path fails loudly, or document why the repository rules make that path impossible.

## Branch Protection Setup

After `network-unit.yml` has run at least once on the protected branch, configure branch protection or a repository ruleset to require:

- `Network Unit Tests / Network CI config gate`
- `Network Unit Tests / iOS unit gate`
- `Network Unit Tests / iOS coverage artifacts`
- `Network Unit Tests / Android JVM unit gate`

Use the exact check names emitted by GitHub if the UI shows a prefix/suffix variation. The release gate is not complete until CI evidence shows the Android JVM job ran from the iOS workflow using:

- `MAVIO_ANDROID_REPOSITORY=<android-owner>/<android-repo>`
- `.github/network-ci/android-ref.txt` contains the reviewed Android commit SHA.
- `MAVIO_NETWORK_CONTRACT_FIXTURES=${{ github.workspace }}/mavio_ios/NetworkContractFixtures`

## Local verification

- `ruby -e 'require "yaml"; YAML.load_file(".github/workflows/network-unit.yml"); puts "ok"'`
- `ruby Scripts/validate-network-ci-config.rb`
- `rg -n "MAVIO_ANDROID_REPOSITORY|android-ref.txt|MAVIO_NETWORK_CONTRACT_FIXTURES|if:" .github/workflows/network-unit.yml .github/workflows/network-real-backend.yml`
