Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Preserve monotonic Android upload progress across retry/replay attempts.

## Acceptance criteria

- [x] A focused network test proves replayed upload progress does not reset or decrease after retry.
- [x] Terminal `1.0` remains reserved for decode success.
- [x] Existing upload retry and runtime contract tests pass.

## Blocked by

None - can start immediately.

## Completion notes

- Android network module: `c3be7b2 fix: keep upload retry progress monotonic`
- Android root pointer: `77dde26 chore: update network module for monotonic upload progress`
- Added focused regression coverage for upload retry progress monotonicity.
- Verified focused upload retry tests and runtime contract fixture tests.
