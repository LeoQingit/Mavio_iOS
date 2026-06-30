Status: complete

# iOS Upload Final Progress After Endpoint Success

## Problem

URLSession-backed iOS uploads can emit terminal progress `1.0` after transport response collection but before endpoint status-code validation and response decoding. A failed HTTP response or decode failure can therefore look complete to UI/business observers before `send` throws.

## Scope

- Keep URL/host/path/baseURL input-defense work deferred.
- Align iOS endpoint upload progress with Android: terminal `1.0` means endpoint send succeeded, not merely that bytes were written and a response arrived.
- Keep lower-level `URLSessionNetworkSession.upload` transport behavior focused on byte transfer progress.

## Acceptance Criteria

- [x] URLSession-backed endpoint upload HTTP failure does not report terminal `1.0`.
- [x] URLSession-backed endpoint upload decode failure does not report terminal `1.0`.
- [x] URLSession-backed endpoint upload success still reports terminal `1.0`.
- [x] Focused Swift tests pass.

## Verification

- RED: `swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests.testPipelineUploadDataHTTPFailureDoesNotReportCompletionProgress|NetworkPipelineTests.testPipelineUploadDataDecodeFailureDoesNotReportCompletionProgress'` failed before the implementation because both tests observed terminal `1.0`.
- GREEN: the same focused command passed after moving endpoint final-progress emission to the success path.
- Regression: `swift test --package-path Packages/MavioNetwork` passed with 389 tests.
