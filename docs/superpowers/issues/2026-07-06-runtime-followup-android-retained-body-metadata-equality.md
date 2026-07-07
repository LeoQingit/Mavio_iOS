## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-runtime-review-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-runtime-review-followup.md`

## What to build

Status: complete

Align Android `RetainedResponseBody` equality and hash semantics with iOS safe metadata semantics so public value comparison does not depend on retained raw bytes.

## Acceptance criteria

- [x] Android retained bodies with different raw bytes but identical safe metadata compare equal.
- [x] Android retained bodies with identical safe metadata produce the same hash code.
- [x] Android network error equality follows the retained-body metadata semantics.
- [x] Existing iOS metadata-only equality test remains the parity reference.

## Completion notes

- Android `RetainedResponseBody.equals/hashCode` now use safe metadata rather than retained raw bytes.
- Added Android `ByteArraySemanticsTest` coverage for retained body equality/hash and `NetworkError` body equality inheritance.
- Verified with `:mavio-network:test --tests 'com.mavio.network.ByteArraySemanticsTest'`.
- Reviewer approved alignment with iOS metadata-only semantics.

## Blocked by

None.
