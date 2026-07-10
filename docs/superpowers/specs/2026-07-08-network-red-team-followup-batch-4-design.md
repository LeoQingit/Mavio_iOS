# Network Red-Team Follow-Up Batch 4 Design

## Goal

Close the latest P1/P2 review findings while preserving the existing network runtime scope and avoiding deferred URL/host/path/baseURL input-defense work.

## Decisions

- Protected endpoints with no current token must enter login-required on both platforms.
- Runtime fixes take priority over test-only hardening.
- CI trust-root files must be protected in source and verifiable by local scripts; remote GitHub enforcement is reported separately if it cannot be changed safely from this session.
- Cross-platform parity fixes should prefer the simpler existing semantic when possible. If a finding is intentionally platform-specific, document and test the contract instead of silently drifting.

## Slices

1. CI trust-root hardening: expand CODEOWNERS coverage and branch-protection verification for CODEOWNERS review.
2. iOS refresh-failure race: remove the await window that lets an existing pending clear complete before the second failure is counted.
3. No-token login-required: add app-level behavior on both platforms so protected requests without a token invalidate into login-required.
4. Parity closeout: address cancellation-after-commit, borrowed-client upload close, and retry classification either by code or explicit contract tests.
5. Test hardening: replace the highest-risk source-shape checks with behavior/fail-closed probes where the cost is local and bounded.

## Testing

Use TDD vertical slices. Each behavior gets a focused failing test first, then minimal implementation, then focused verification. Full gate runs are not required for every slice because the worktree already contains many unrelated dirty changes, but changed critical paths must be exercised.
