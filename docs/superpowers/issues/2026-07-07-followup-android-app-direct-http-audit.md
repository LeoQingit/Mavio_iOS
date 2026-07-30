Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-review-p1-remediation.md`

## What to build

Widen the Android app networking source audit so app-layer production code cannot bypass `MavioAPIClient`/`NetworkClient` by using fully qualified direct HTTP transports.

## Acceptance criteria

- [ ] The app networking audit rejects direct `okhttp3.` usage even without an `import okhttp3...` statement.
- [ ] The audit rejects direct `HttpURLConnection`, `.openConnection(`, and `java.net.http` usage in app production sources.
- [ ] The audit does not flag test sources or framework-owned transport implementation.
- [ ] A negative fixture or temporary source sample proves the guard fails on a fully qualified direct transport call.

## Blocked by

None - can start immediately.
