Status: closed

# Mavio Documented Header Contract

## What to build

Replace the old Mavio client header contract with the Scalar/OpenAPI documented header contract throughout the package. The slice is complete when Mavio-owned requests emit only the new App/platform headers and package tests no longer depend on old device-info properties.

## Acceptance criteria

- [x] `DeviceInfoProviding` exposes `appCode`, `appVersion`, `appPlatform`, and `appPlatformVersion`.
- [x] Mavio request preparation sends only `X-App-Code`, `X-App-Version`, `X-App-Platform`, `X-App-Platform-Version`, and `X-App-Time` as managed client headers.
- [x] Old headers `X-Client-Time`, `X-App-Id`, `X-OS-Name`, `X-OS-Version`, and `X-Device-Model` are not sent.
- [x] Package test fixtures and auth pipeline tests compile against the new device-info contract.
- [x] Focused package tests for the new header contract pass.

## Resolved dependency

- docs/superpowers/issues/2026-06-25-mavio-package-sdk-endpoint-contract.md

## Resolution

- `DeviceInfoProviding` and app-side `AppDeviceInfoProvider` now expose the documented app/platform contract only.
- `EndpointRequestPreparer` emits the documented Mavio-owned client headers and filters caller-provided managed or retired Mavio header names.
- `EndpointPreparationTests` and shared header-policy fixtures cover documented headers, retired header absence, and caller header smuggling protection for Mavio-owned requests.

## Verification

- Subagent reviewer `019f13b5-0e89-7b12-bd9d-1bd87a16cc7d` concluded `SATISFIED`.
- `swift test --package-path Packages/MavioNetwork --filter 'EndpointPreparationTests/(testMavioRefreshableEndpointIncludesDocumentedClientHeadersAndAuthorization|testMavioNoAuthEndpointIncludesClientHeadersAndOmitsAuthorization|testMavioEndpointStripsFrameworkOwnedHeaders|testAppTimeHeaderRemainsISO8601Parseable)'` passed: 4 tests, 0 failures.
- `swift test --package-path Packages/MavioNetwork --filter HeaderPolicyContractFixtureTests` passed: 1 test, 0 failures.
