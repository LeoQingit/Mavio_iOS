# Preserve Android Native Transient Auth Failures

Status: complete

## What to build

Classify native timeout and unknown-host refresh failures as transient across reactive, proactive, and manual refresh entry points, before terminal auth cleanup.

## Acceptance criteria

- Exact timeout/unknown-host failures escape without terminal failure report.
- Current session/token is not cleared for these failures.
- Fatal and cancellation identity take precedence.
- Existing terminal refresh invalidation behavior is unchanged.
- Proactive refresh preserves an available old-token fallback; a later real `401` remains authoritative.

## Verification

- Nine native timeout/DNS path regressions and four ambient-cancellation precedence regressions were driven RED-GREEN.
- Focused auth controls and source audit passed.
- Independent re-review found no remaining P1/P2/P3 issues.
