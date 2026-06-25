Status: ready-for-agent

# Mavio Documented Header Contract

## What to build

Replace the old Mavio client header contract with the Scalar/OpenAPI documented header contract throughout the package. The slice is complete when Mavio-owned requests emit only the new App/platform headers and package tests no longer depend on old device-info properties.

## Acceptance criteria

- [ ] `DeviceInfoProviding` exposes `appCode`, `appVersion`, `appPlatform`, and `appPlatformVersion`.
- [ ] Mavio request preparation sends only `X-App-Code`, `X-App-Version`, `X-App-Platform`, `X-App-Platform-Version`, and `X-App-Time` as managed client headers.
- [ ] Old headers `X-Client-Time`, `X-App-Id`, `X-OS-Name`, `X-OS-Version`, and `X-Device-Model` are not sent.
- [ ] Package test fixtures and auth pipeline tests compile against the new device-info contract.
- [ ] Focused package tests for the new header contract pass.

## Blocked by

- docs/superpowers/issues/2026-06-25-mavio-package-sdk-endpoint-contract.md
