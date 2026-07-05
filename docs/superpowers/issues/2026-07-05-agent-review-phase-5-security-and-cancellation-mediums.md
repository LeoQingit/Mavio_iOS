Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Close Medium runtime/security findings: caller-controlled iOS `NSError.domain` diagnostics, logging diagnostic schema drift where practical, and Android direct refresh cancellation after commit.

## Acceptance criteria

- [ ] iOS diagnostic test proves unknown `NSError.domain` text is not logged verbatim.
- [ ] Known system NSError domains still produce useful coarse diagnostics.
- [ ] Android direct refresh callers observe cancellation rather than success when cancelled during or just after commit.
- [ ] Focused SwiftPM and Android `TokenRefreshCoordinatorTest` tests pass.
- [ ] Security/parity and code-quality reviewers approve.

## Blocked by

- `2026-07-05-agent-review-phase-3-ios-terminal-401-reporting.md`
