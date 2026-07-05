Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Reconcile cross-repo CI pin files and review-state documentation so they describe the commits actually under review and honestly list human-owned release-gate blockers.

## Acceptance criteria

- [ ] iOS `android-ref.txt` points at the intended current Android root commit.
- [ ] Android `ios-ref.txt` points at the intended current iOS root commit.
- [ ] Review README and phase8 no longer present stale pins as current.
- [ ] Human-owned GitHub setup blockers are documented as still open.
- [ ] TLS wording does not overclaim Android explicit TLS version enforcement.
- [ ] iOS and Android CI config validators pass.
- [ ] CI/docs reviewers approve.

## Blocked by

- `2026-07-05-agent-review-phase-1-android-token-generation.md`
- `2026-07-05-agent-review-phase-2-android-borrowed-auth-capabilities.md`
- `2026-07-05-agent-review-phase-3-ios-terminal-401-reporting.md`
