Status: ready-for-human

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Fail closed on network CI gate configuration and make remote branch protection verifiable. The validator must reject no-op critical workflow steps, and maintainers must have a script and checklist for required branch protection on both repos.

## Acceptance criteria

- [ ] Replacing the Android JVM network test step with `run: true` makes `Scripts/validate-network-ci-config.rb` fail.
- [ ] Replacing the synchronized real backend test step with `run: true` makes `Scripts/validate-network-ci-config.rb` fail.
- [ ] A read-only branch protection verification script reports missing protection and missing required network checks clearly.
- [ ] Documentation lists the required branch protection settings for `LeoQingit/Mavio_iOS/main` and `LeoQingit/Mavio_Android/main`.
- [ ] If credentials allow, remote branch protection is enabled; otherwise the remaining GitHub UI/API action is reported explicitly.

## Blocked by

Human GitHub permissions may be required to enable remote branch protection.
