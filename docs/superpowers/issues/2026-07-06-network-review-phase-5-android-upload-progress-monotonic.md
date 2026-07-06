Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Preserve monotonic Android upload progress across retry/replay attempts.

## Acceptance criteria

- [ ] A focused network test proves replayed upload progress does not reset or decrease after retry.
- [ ] Terminal `1.0` remains reserved for decode success.
- [ ] Existing upload retry and runtime contract tests pass.

## Blocked by

None - can start immediately.
