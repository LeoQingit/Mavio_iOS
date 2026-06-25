Status: ready-for-agent

# Mavio App JWT Refresh Wiring

## What to build

Wire the App target to the package SDK refresh endpoint and new device-info protocol. The slice is complete when App refresh loads backend `JwtDetail`, converts it into the App `Token`, sends the current Bearer token to `/sessions/current/refresh`, and avoids recursive refresh.

## Acceptance criteria

- [ ] `AppDeviceInfoProvider` conforms to the new `DeviceInfoProviding` fields without using `UIDevice.current` or `@MainActor`.
- [ ] `AppAuthSessionCoordinator` loads `JwtDetail` and stores `Token(token:expiresAt:)` using `expiresAtDate`.
- [ ] `MavioAPIClient` refresh wiring uses `MavioAuthAPI.refreshSession()` and supplies the current Bearer token for the refresh request.
- [ ] Old `TokenRefreshEndpoint` usage is removed from App code.
- [ ] App network wiring tests prove the refresh URL is `/sessions/current/refresh` and includes `Authorization: Bearer <current-token>`.

## Blocked by

- docs/superpowers/issues/2026-06-25-mavio-package-sdk-endpoint-contract.md
- docs/superpowers/issues/2026-06-25-mavio-documented-header-contract.md
