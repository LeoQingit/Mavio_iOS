Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Prevent a late Android auth failure cleanup from clearing a newer app session committed after the failing request observed its token.

## Acceptance criteria

- [ ] A focused app-networking test proves stale failure cleanup does not clear a newer token.
- [ ] Fresh failure cleanup still clears the current token and user session.
- [ ] Existing overlapping failure cleanup gate behavior remains intact.

## Blocked by

None - can start immediately.
