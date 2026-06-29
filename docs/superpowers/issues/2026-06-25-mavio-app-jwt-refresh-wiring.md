Status: closed

# Mavio App JWT Refresh Wiring

## What to build

Wire the App target to the package SDK refresh endpoint and new device-info protocol. The slice is complete when App refresh loads backend `JwtDetail`, converts it into the App `Token`, sends the current Bearer token to `/sessions/current/refresh`, and avoids recursive refresh.

## Acceptance criteria

- [x] `AppDeviceInfoProvider` conforms to the new `DeviceInfoProviding` fields without using `UIDevice.current` or `@MainActor`.
- [x] `AppAuthSessionCoordinator` loads `JwtDetail` and stores `Token(token:expiresAt:)` using `expiresAtDate`.
- [x] `MavioAPIClient` refresh wiring uses `MavioAuthAPI.refreshSession()` and supplies the current Bearer token for the refresh request.
- [x] Old `TokenRefreshEndpoint` usage is removed from App code.
- [x] App network wiring tests prove the refresh URL is `/sessions/current/refresh` and includes `Authorization: Bearer <current-token>`.

## Blocked by

- docs/superpowers/issues/2026-06-25-mavio-package-sdk-endpoint-contract.md
- docs/superpowers/issues/2026-06-25-mavio-documented-header-contract.md

## Resolution

Closed 2026-06-29. Existing App wiring satisfies the slice:

- `Mavio/Networking/AppDeviceInfoProvider.swift` stores immutable `DeviceInfoProviding` fields, reads system version through `ProcessInfo`, and does not use `UIDevice.current` or `@MainActor`.
- `Mavio/Networking/AppAuthSessionCoordinator.swift` loads backend `JwtDetail`, converts it to `Token(token:expiresAt:)` with `expiresAtDate`, stages the loaded token, and commits only accepted refresh results.
- `Mavio/Networking/NetworkClient.swift` wires refresh through `MavioAuthAPI.refreshSession()` using a current-token auth session for the refresh client, avoiding recursive refresh because the SDK refresh endpoint is `.noRefresh`.
- `TokenRefreshEndpoint` is absent from App code.

Verification:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testFactoryProducedClientRefreshUsesFactoryDependencies -only-testing:MavioTests/NetworkWiringTests/testSDKRefreshSessionUsesRefreshPathAndNoRecursiveRefresh -quiet
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAppDeviceInfoProviderCapturesDocumentedImmutableDeviceValues -quiet
```

Both commands passed locally. An initial attempt using `iPhone 16` failed because that simulator is not installed on this machine; it was rerun with the available `iPhone 17` simulator.
