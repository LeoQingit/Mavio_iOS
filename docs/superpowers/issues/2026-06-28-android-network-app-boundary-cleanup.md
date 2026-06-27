Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Keep OkHttp behind the core `mavio-network` transport boundary and make app glue tests exercise public behavior instead of reflection into internal core types. The app module should not have a production OkHttp dependency, and tests should use public `NetworkClient` paths plus MockWebServer.

## Acceptance criteria

- [ ] `mavio-app-networking` no longer declares production `implementation("com.squareup.okhttp3:okhttp:...")`.
- [ ] MockWebServer remains available for tests.
- [ ] A source audit test fails if app main sources import `okhttp3`.
- [ ] `MavioAPIClientTest` no longer uses reflection to instantiate `NetworkTransport`, `CollectedHttpResponse`, or internal `NetworkClient` constructors.
- [ ] App glue behavior tests pass through public APIs and MockWebServer.
- [ ] Full `:mavio-app-networking:test` passes.

## Blocked by

- `docs/superpowers/issues/2026-06-28-android-network-debug-profile-parity.md`
