# Auth Fail-Fast and External Authorization Stripping

Status: closed

## What to build

Prevent authenticated first-party requests from silently becoming anonymous requests, and prevent external destinations from receiving first-party bearer credentials through explicit headers.

## Acceptance criteria

- [x] Authenticated Mavio endpoints fail before network execution when no auth session is available.
- [x] Authenticated Mavio endpoints fail before network execution when the available token is empty.
- [x] `.auth: .none` endpoints keep current behavior.
- [x] External prepared requests strip explicit `Authorization`.
- [x] External prepared requests keep explicit `x-goog-api-key`.
- [x] Existing app upload endpoints still build correctly.

## Blocked by

None - can start immediately.

## Resolution

Closed after verification and one focused test coverage addition.

Evidence:

- `AuthRetryHandler.refreshTokenBestEffortIfNeeded` fails authenticated Mavio requests before prepare/transport when `authSession` is missing.
- `EndpointPipeline.validateAuthorizationToken` rejects nil, empty, or malformed final access tokens before request preparation and network execution.
- `.auth: .none` still bypasses auth token validation and sends without `Authorization`.
- External request preparation strips explicit `Authorization` through the external ambient header denylist.
- External request preparation preserves `x-goog-api-key` while still treating it as sensitive for non-cacheable marking/log redaction.
- App GCS/Gemini upload endpoint sources and `NetworkWiringTests` compile in the app test target.

Changes:

- Added `testRefreshableEndpointWithEmptyRefreshedTokenFailsBeforeSending` to cover the `.refreshable` path where refresh returns an empty token.

Verification:

```sh
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/(testRefreshableEndpointWithoutAuthSessionFailsBeforeSending|testNoRefreshEndpointWithEmptyTokenFailsBeforeSending|testRefreshableEndpointWithEmptyRefreshedTokenFailsBeforeSending|testRefreshableEndpointUnauthorizedWithoutAuthSessionFailsBeforeBodyLimitHandling|testNoAuthEndpointDoesNotRefreshOrNotify|testMavioUnauthorizedWithEmptyBodyMapsToUnauthorizedWithoutBackendEnvelope)|EndpointPreparationTests/(testExternalSensitiveIdentityHeadersMarkFinalRequestNonCacheable|testExternalEndpointStripsExplicitAuthorizationHeader|testPostPutAndPatchUploadsAreAllowed)'
xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing CODE_SIGNING_ALLOWED=NO
```

Results:

- SwiftPM focused tests: 8 tests executed, 0 failures.
- Xcode app test build: `** TEST BUILD SUCCEEDED **`.
