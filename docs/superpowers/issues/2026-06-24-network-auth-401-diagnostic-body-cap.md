# Auth 401 Diagnostic Body Cap

Status: ready-for-agent

## What to build

Bound the amount of data read for an initial refreshable unauthorized response while preserving auth refresh behavior. The initial unauthorized response should not be able to stream unbounded data before token refresh and replay.

## Acceptance criteria

- [ ] Initial refreshable 401 responses stop reading at the diagnostic cap.
- [ ] The auth refresh/replay decision still runs after the capped initial 401.
- [ ] Terminal retry 401 responses still enforce the endpoint response body limit.
- [ ] Refresh failure notification remains once-only when retry terminal 401 fails.
- [ ] Managed-session transport path has end-to-end regression coverage.

## Blocked by

None - can start immediately.
