# iOS collected body should preserve oversized backend error summaries

Status: complete

## What to build

iOS HTTP failure classification should decode backend error code/message summaries from `CollectedHTTPBody` even when the real URLSession collector retained only a diagnostic prefix of an oversized body. The behavior must match the existing intent of preserving metadata while dropping oversized detail.

## Acceptance criteria

- [x] A collected body with retained bytes at the diagnostic cap and an observed byte count above the cap still produces a `NetworkError.backend` summary when code/message are present.
- [x] 401 refreshable unauthorized classification uses the same body-aware decode path.
- [x] Focused Swift tests cover the collected-body path, not only the direct `Data` helper path.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests|NetworkPipelineTests/testEndpointFailureClassifierMapsRefreshableUnauthorizedAndTerminalFailures'`

## Blocked by

None - can start immediately.
