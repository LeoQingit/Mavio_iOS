# Auth 401 Diagnostic Body Cap

Status: closed

## What to build

Bound the amount of data read for an initial refreshable unauthorized response while preserving auth refresh behavior. The initial unauthorized response should not be able to stream unbounded data before token refresh and replay.

## Acceptance criteria

- [x] Initial refreshable 401 responses stop reading at the diagnostic cap.
- [x] The auth refresh/replay decision still runs after the capped initial 401.
- [x] Terminal retry 401 responses still enforce the endpoint response body limit.
- [x] Refresh failure notification remains once-only when retry terminal 401 fails.
- [x] Managed-session transport path has end-to-end regression coverage.

## Blocked by

None - can start immediately.

## Resolution

Closed as already satisfied by the current iOS implementation and regression tests.

Evidence:

- Initial refreshable 401 requests are tagged with diagnostic response body limit status codes before transport execution.
- The URLSession delegate-router path cancels the data task once the diagnostic cap is reached; the raw `bytes(for:)` path also cancels the task before returning the capped diagnostic body.
- Initial 401s remain endpoint-body-limit exempt so the auth refresh/replay decision can still run after diagnostic truncation.
- Retried terminal 401 responses are marked for endpoint response body limit enforcement and map to `NetworkError.responseTooLarge`.
- Terminal retry 401 refresh-failure notification remains guarded by the retry token context and once-only gate.
- Managed URLSession coverage exists for retry terminal 401 body limit/notification and initial diagnostic-cap early stop behavior.

Verification:

```sh
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/(testRefreshableEndpoint401BodyLimitDoesNotBlockRefreshRetry|testRefreshableEndpointManagedSessionRetryUnauthorizedBodyLimitThrowsResponseTooLargeAndNotifiesOnce|testRefreshableEndpointInitialFactoryManagedURLSessionUnauthorizedRetainsObservedBodyMetadataAfterRefreshFailure|testRefreshableEndpointInitialBorrowedURLSessionUnauthorizedRetainsObservedBodyMetadataAfterRefreshFailure|testConcurrentSharedRefreshReplayUnauthorizedBodyLimitReportsRefreshFailureOnce)'
```

Result: 5 tests executed, 0 failures.
