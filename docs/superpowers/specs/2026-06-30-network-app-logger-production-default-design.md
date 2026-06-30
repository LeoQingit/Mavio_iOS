# Network App Logger Production Default Design

## Goal

Production-style app network client assembly must not emit network observation metadata unless a caller explicitly injects a logger.

## Decisions

- Keep both core network packages unchanged: core iOS `NetworkClient` and Android `NetworkClient` already default to `NoopNetworkLogger`.
- Change only app glue defaults:
  - iOS `MavioAPIClient.Dependencies` defaults to `NoopNetworkLogger()`.
  - Android `MavioAPIClient.Dependencies.production`, `.static`, and `.placeholderForTesting` default to `NoopNetworkLogger()`.
- Keep `AppNetworkLogger` available and unchanged for explicit debug or diagnostic injection.
- Preserve dependency propagation: when a caller explicitly provides a logger, the main client and refresh/auth helper clients receive that same logger.

## Non-Goals

- Do not add build-type detection or compile-time debug gates in this slice.
- Do not change event schema, redaction, OSLog formatting, or Android sink behavior for explicitly injected `AppNetworkLogger`.
- Do not change URL, host, baseURL, path, retry, replay, or upload behavior.

## Test Strategy

- Update focused iOS wiring tests to assert default dependencies are silent and explicit app logger injection still propagates.
- Add or update Android app-networking tests to assert production/static/placeholder default dependencies are silent and explicit app logger injection still propagates.
- Run only focused tests first for RED/GREEN, then a small relevant suite for regression.
