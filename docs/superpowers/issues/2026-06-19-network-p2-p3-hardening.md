> **Superseded 2026-06-19:** Use `docs/superpowers/issues/2026-06-19-network-p2-p3-final-remediation.md` as the active issue list. This earlier hardening issue set is retained only for audit history.

# MavioNetwork P2/P3 Hardening Issues

Status: superseded-by-later-hardening

## 1. AFK: Lock External Request Boundaries

## What to build

Reject encoded upload URL path bypasses, prevent ambient external headers/cookies, and redact upload session path tokens from logs.

## Acceptance criteria

- [x] GCS and Gemini validators reject `%2f`, `%5c`, raw `.`, raw `..`, `%2e`, `%2e%2e`, and percent-encoded control characters in path segments.
- [x] External requests strip `Cookie`, `Set-Cookie`, `Host`, `Forwarded`, arbitrary `X-Forwarded-*`, and `Proxy-Authorization`.
- [x] External requests preserve explicit `Authorization`.
- [x] External requests set `httpShouldHandleCookies = false`.
- [x] Known upload path session IDs are redacted from log URLs.

## Blocked by

None - can start immediately.

## 2. AFK: Make Cancellation Side-Effect Free

## What to build

Prevent session-mutating refresh failure callbacks, decoder returns, direct uploads, and missing-file progress fallback from doing work after cancellation.

## Acceptance criteria

- [x] Refresh failure that cancels the current task before throwing does not call `onRefreshFailed()`.
- [x] A decoder that cancels the current task before returning causes `send` to throw `CancellationError`.
- [x] Pre-cancelled direct upload throws `CancellationError` without progress.
- [x] Missing-file upload fallback does not report progress after cancellation.

## Blocked by

None - can start immediately.

## 3. AFK: Own URLSession Lifecycle and 401 Metadata

## What to build

Hide raw public `URLSession` invalidation surface and preserve safe oversized `401` backend summaries without retaining oversized raw bodies across refresh awaits.

## Acceptance criteria

- [x] `ManagedURLSession.urlSession` is no longer public.
- [x] Callers can inspect `ManagedURLSession.configuration`.
- [x] Oversized Mavio `401` errors retain no more than 256 KiB.
- [x] Oversized Mavio `401` backend `code` and `msg` summary are still decoded from original bytes.

## Blocked by

None - can start immediately.

## 4. AFK: Clean Retry Logs, Progress Retention, and Historical Docs

## What to build

Remove duplicate retry failure logs, release cancelled queued progress closures, and place superseded warnings at the top of historical docs that mention removed APIs.

## Acceptance criteria

- [x] Terminal retry failure logs once for the retry attempt.
- [x] Queued progress callbacks do not call or retain user progress closures after cancellation.
- [x] Historical docs/plans/issues with removed API names start with a superseded warning.

## Blocked by

Issues 1-3 reduce conflict risk but are not semantic blockers.

## 5. AFK: Final Verification and Review

## What to build

Run full verification and perform final spec/code-quality review.

## Acceptance criteria

- [x] `swift test --package-path Packages/MavioNetwork` passes.
- [x] App wiring tests pass when simulator tooling is available.
- [x] Stale-symbol grep has no live unsuperseded findings.
- [x] Final review has no open P1/P2/P3 findings in scope.

## Blocked by

Issues 1-4.
