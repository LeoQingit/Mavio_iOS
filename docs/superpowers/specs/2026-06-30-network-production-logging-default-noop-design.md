# Network Production Logging Default Noop Design

## Problem

The network frameworks already use structured events that avoid raw header/body/token leakage, but production defaults must also avoid writing request metadata to process logs. Android app glue currently keeps dependency defaults as `NoopNetworkLogger`, yet `AppNetworkLogger()` itself has a default sink of `System.err.println`. That leaves an easy production footgun: constructing the app logger without a sink writes network metadata to stderr.

iOS app glue defaults to `NoopNetworkLogger`; `AppNetworkLogger` only writes OSLog when explicitly passed into dependencies.

## Decision

Use Option A: logging stays explicit opt-in and production defaults remain no-op.

- Do not change the public network event model.
- Do not add debug/release build-profile logic for logging in this slice.
- Change Android `AppNetworkLogger` so its no-argument constructor is a no-op.
- Preserve the existing explicit-sink constructor behavior for tests and debug wiring.
- Add behavior and source-shape tests that prevent `System.err.println` from returning as a default network logger sink.
- Keep iOS unchanged except for relying on the existing default-Noop wiring tests.

## Expected Behavior

- `MavioAPIClient.Dependencies.production(...)`, `.static(...)`, and `.placeholderForTesting(...)` continue to default to `NoopNetworkLogger`.
- `AppNetworkLogger()` produces no output.
- `AppNetworkLogger { line -> ... }` emits `event.toString()` to that explicit sink.
- No production app-networking source contains `System.err.println` in logger defaults.

## Test Strategy

- Android TDD:
  - Add a failing test proving `AppNetworkLogger()` does not call a default stderr sink. Because stderr is not directly injectable, assert by source-shape that the file no longer contains `System.err.println`.
  - Keep/adjust the existing explicit sink test so `AppNetworkLogger(lines::add)` still emits.
  - Keep existing dependency default tests asserting `NoopNetworkLogger`.
- iOS:
  - Existing `NetworkWiringTests` already assert default dependencies use `NoopNetworkLogger` and explicit `AppNetworkLogger` is preserved.

## Non-Goals

- No endpoint behavior changes.
- No logging level/filter API.
- No debug profile auto-logger.
- No changes to URL/host/path/baseURL input defense.
