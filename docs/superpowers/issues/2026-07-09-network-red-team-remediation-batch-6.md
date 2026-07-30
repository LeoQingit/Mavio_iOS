Status: complete
Labels: bug, hardening, network, parity, ci, tdd

# Network Red-Team Remediation Batch 6

## What to build

Fix the latest multi-agent review findings that can be resolved in source:

- Android parent repository must treat the `mavio-network` submodule gitlink as a CODEOWNERS-protected CI trust-root path.
- Branch-protection documentation must match the verifier-required check contexts.
- Local network gate scripts must expose a strict evidence mode so local release evidence cannot be silently weakened by skip or threshold environment variables.
- Retry HTTP status shared fixtures must include pipeline-level coverage, not only policy-helper coverage.
- Protected missing-token semantics must be explicitly layered: app adapters convert missing current tokens into login-required invalidation; core network pipeline fail-fast remains an invalid request.

Remote GitHub branch-protection enforcement remains a human/repository-setting task unless explicitly run with suitable credentials.

## Acceptance criteria

- [x] Android `.github/CODEOWNERS` covers the plain `mavio-network` gitlink.
- [x] Android network CI validator requires CODEOWNERS ownership for the plain `mavio-network` gitlink and rejects ownerless/commented variants.
- [x] Network review docs list the same Android required check contexts as `verify-branch-protection.sh`.
- [x] Local strict evidence mode rejects coverage threshold overrides and single-platform skips.
- [x] Shared retry HTTP status fixtures have at least one end-to-end pipeline assertion on each platform.
- [x] Protected missing-token contract documents app-layer login-required responsibility and core-layer invalid-request responsibility.
- [x] Focused tests and validators pass.

## Blocked by

Remote branch protection changes are HITL: repository settings must require CODEOWNERS review and required checks on both iOS and Android `main`.
