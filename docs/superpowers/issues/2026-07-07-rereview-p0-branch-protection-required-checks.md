Status: ready-for-human

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

Make branch-protection verification reflect actual PR-required checks, and treat the cross-platform real-backend workflow as a manual release/HITL gate rather than a PR-required context.

## Acceptance criteria

- [x] `verify-branch-protection.sh` does not require workflow-dispatch-only real-backend jobs as PR contexts.
- [x] `validate-network-ci-config.rb` rejects required-check lists that include jobs that cannot run on PRs.
- [x] Running `bash Scripts/verify-branch-protection.sh` clearly reports missing GitHub protection until a human configures it.
- [x] Documentation identifies the exact automatic checks that must be required on `main`.

## Verification

- RED: `ruby Scripts/validate-network-ci-config.rb` failed after adding the manual-only required-context assertion while `Cross-platform real backend` was still listed as required.
- GREEN: `ruby Scripts/validate-network-ci-config.rb` passed after removing the manual real-backend job from required contexts.
- EXPECTED REMOTE FAILURE: `bash Scripts/verify-branch-protection.sh` currently fails with `error: LeoQingit/Mavio_iOS/main is not protected`, confirming the remaining work is human GitHub configuration rather than a misleading real-backend required-context mismatch.
- REVIEW: Subagent review found the remote verifier also needed to reject already-configured manual-only required contexts. Fixed with `ios_forbidden_contexts` and a remote absence check, guarded by `validate-network-ci-config.rb`.

## Blocked by

Human GitHub repository permission is required to actually enable remote branch protection.
