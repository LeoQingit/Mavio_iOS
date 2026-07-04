# Network Review Agent Remediation Design

## Scope

Fix the actionable findings from the latest multi-agent network review without changing URL, host, path, or baseURL input validation behavior.

## Runtime Behavior

- Android response collection must match iOS diagnostic-capped backend summary behavior: retain at most 256 KiB, scan at most 1 MiB, recover top-level backend `code` and `msg` when they appear after the retained prefix, and preserve cancellation/fatal error behavior.
- Android upload progress callbacks must treat `CancellationException` as cancellation, not best-effort observer failure.
- Retry/replay attempts must not start after their logical budget reaches zero. “No deadline” and “deadline exhausted” must be distinct states.
- Android coordinated proactive refresh fallback for non-auth network failures remains a policy decision; this pass will not change it unless a failing test proves stale-token side effects beyond the current accepted fallback behavior.

## Logs And Diagnostics

- Real-backend smoke and lifecycle output must not include disposable email values in normal progress, failure messages, nested error descriptions, or cleanup diagnostics.
- Base URL output in test logs must be reduced to non-secret origin or omitted where the log is uploaded as CI artifact.
- Backend diagnostic summaries continue to report only presence and byte metadata, never response-controlled backend code, backend message, raw body, token, or password hash.

## CI And Submission Boundary

- Staged submodule changes must be self-contained: staged files cannot reference unstaged source/API changes.
- Parent repositories must not rely on recursive checkout of dirty submodule work. Submodule gitlinks can only be finalized after submodule commits.
- Android fixture mirror validation currently proves mirror self-consistency, not cross-repo canonical governance. Cross-repo canonical pinning remains a repo-governance issue unless a canonical checkout is available in CI.

## Verification

- Focused red/green tests for each behavior change.
- iOS MavioNetwork package tests.
- iOS backend smoke tool tests.
- Android `:mavio-network:check`.
- Android wrapper and fixture mirror validators.
- CI config validator and diff whitespace checks.
