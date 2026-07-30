# Round 3 Phase 1: iOS Retry Budget Parity

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-3-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-3.md`

## What to build

Make iOS 401 replay consume the same shared retry budget as HTTP status retry and transient transport retry, matching Android observable behavior.

## Acceptance criteria

- [x] iOS 401 replay recurses with the carried retry budget instead of resetting to `1`.
- [x] The composite retry test expects Android parity: three requests, one sleep, and terminal transient failure after the shared budget is exhausted.
- [x] Focused SwiftPM retry test passes.
- [x] No URL/host/path/baseURL input-defense behavior changes.

## Blocked by

None - can start immediately.

## Completion notes

- Updated the existing composite retry test first to expect Android parity: three requests, one retry sleep, unchanged auth policy sequence, and only old/old/new authorization headers.
- RED confirmed the previous iOS behavior still sent five requests and slept three times.
- Changed the 401 replay recursion to carry `transportAttempt + 1`, sharing the retry budget across HTTP status retry, auth replay, and transport retry.
- Added coverage proving 401 replay does not start after the shared retry count budget is already exhausted.
- No URL, host, path, baseURL, or public API behavior was changed.

## Verification

```bash
swift test --package-path Packages/MavioNetwork --filter testHTTPRetryAuthReplayAndTransportRetryRemainBounded
```

- RED before implementation: failed with request count `5` vs `3`, sleep count `3` vs `1`, and authorization headers old/old/new/new/new vs old/old/new.
- GREEN after implementation: passed with 1 test, 0 failures.
