## What to build

Configure GitHub remote branch protection or rulesets so documented network required checks are actually enforced on both main branches.

## Acceptance criteria

- [ ] `LeoQingit/Mavio_iOS/main` requires `Network CI config gate`, `iOS unit gate`, `iOS coverage artifacts`, and `Android JVM unit gate`.
- [ ] `LeoQingit/Mavio_iOS/main` does not require manual-only `Cross-platform real backend`.
- [ ] `LeoQingit/Mavio_Android/main` requires `android-network-unit`.
- [ ] `Scripts/verify-branch-protection.sh` exits 0.

## Blocked by

Repository-owner GitHub permission if the current token cannot update branch protection or rulesets.
