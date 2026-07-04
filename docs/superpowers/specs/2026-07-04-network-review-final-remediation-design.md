# Network Review Final Remediation Design

## Scope

Fix the actionable findings from the July 4 follow-up multi-agent review while preserving the existing decision to defer URL, host, path, and baseURL input-defense work.

## Approach

Use narrow runtime fixes with TDD. Android 401 replay must match iOS by checking the logical retry budget before forcing token refresh. Real-backend runners must fail closed when target tests are skipped. Fixture guards must detect stale shared/bundled drift. Low-risk diagnostics fixes should improve observability without logging response bodies or secrets.

## Included Findings

- Android 401 reactive replay starts token refresh before checking remaining logical budget.
- Real-backend runners can pass when target tests are skipped.
- Android standalone fixture strict mode can point at bundled mirror without proving freshness.
- iOS CLI smoke usernames can collide under concurrent runs.
- CLI smoke cleanup failures are not attached to the thrown failure.
- Android proactive refresh custom exceptions do not trigger refresh-failure notification.
- Android backend code diagnostics should not echo response-derived strings.
- iOS diagnostic capped responses should use known large Content-Length to avoid waiting for a slow body.
- iOS oversized backend summaries should retain bounded code when msg is outside the retained prefix.
- iOS empty decoder invalid-response failures need decoder-stage metadata.
- iOS retry-idempotency smoke count should cover the fifth fixture case.
- Retry HTTP status fixture docs should state that the shared file is a policy fixture, not an end-to-end pipeline fixture.

## Deferred

Android response body ownership/copy reduction is a larger internal representation refactor. It should be tracked as a separate issue with targeted benchmarks and compatibility tests before changing the public mutable `ByteArray` boundary.

## Excluded

Manual baseURL/userinfo/query/host allowlist hardening remains out of scope for this pass by prior instruction.

## Verification

Each behavior change gets a failing test before implementation. Final verification runs focused SwiftPM tests, focused Android Gradle tests, shell syntax/config validators, and `git diff --check` across the affected repositories.
