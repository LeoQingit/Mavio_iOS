# Network Review Final Remediation

Status: ready-for-review

## What to build

Close the actionable runtime, parity, CI, fixture, and diagnostics findings from the July 4 follow-up review. Do not include deferred URL/host/path/baseURL input-defense work.

## Acceptance criteria

- [x] Android 401 reactive replay does not force refresh when the logical retry budget is exhausted.
- [x] Real-backend runners fail if the target XCTest/JUnit/instrumentation test is skipped.
- [x] iOS and Android fixture smoke guards cover the current retry-idempotency fixture set.
- [x] Android standalone fixture strict mode cannot silently validate only against a stale bundled mirror.
- [x] iOS CLI smoke disposable usernames are collision-resistant under concurrent runs.
- [x] Cleanup failures in iOS CLI smoke are attached to the reported failure.
- [x] Android proactive refresh custom exceptions trigger refresh-failure notification.
- [x] Android backend diagnostics no longer log raw response-derived `backend.code`.
- [x] iOS decoder/collector diagnostics improve without unbounded body retention.
- [x] Large Android response body copy reduction is tracked separately.

## Blocked by

No implementation blocker remains for this review slice. Android Gradle execution still requires a local JDK 17+.
