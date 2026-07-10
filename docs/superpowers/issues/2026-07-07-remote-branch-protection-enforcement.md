Status: ready-for-human

## What to build

Configure GitHub remote branch protection or rulesets so documented network required checks are actually enforced on all network trust-root main branches.

## Acceptance criteria

- [ ] `LeoQingit/Mavio_iOS/main` requires `Network CI config gate`, `iOS unit gate`, `iOS coverage artifacts`, and `Android JVM unit gate`.
- [ ] `LeoQingit/Mavio_iOS/main` does not require manual-only `Cross-platform real backend`.
- [ ] `LeoQingit/Mavio_Android/main` requires `android-network-ci-configuration` and `android-network-unit`.
- [ ] `LeoQingit/MavioNetworkAndroid/main` requires `android-network-ci-configuration` and `android-network-unit`.
- [ ] Required checks are bound to GitHub Actions source, not any-source or same-name non-Actions statuses.
- [ ] `Scripts/verify-branch-protection.sh` exits 0.

## Blocked by

Repository-owner GitHub permission if the current token cannot update branch protection or rulesets.
