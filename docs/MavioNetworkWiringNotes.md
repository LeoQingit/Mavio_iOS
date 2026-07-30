# MavioNetwork Wiring Notes

The main project is intentionally a green wiring host for the local `MavioNetwork` package.

Keep these points when reconnecting the full app:

- App code must provide concrete implementations for auth session, device, logging, and environment concerns. In this green host those are `AppAuthSessionCoordinator`, `AppDeviceInfoProvider`, `AppNetworkLogger`, and `AppNetworkEnvironmentProvider`.
- Keep a shared, long-lived `MavioNetwork.NetworkClient` behind the app-side `MavioAPIClient` facade. Each default client owns its own token refresh coordinator, so creating many short-lived clients also creates many independent refresh single-flight scopes. The green execution surface is `Endpoint<Response>` through `MavioAPIClient.send`.
- The shared app client must retain the `ManagedURLSession` returned by `MavioAPIClient.createCustomSession(configuration:)`. If wiring directly to the package, use the public `URLSessionNetworkSession.makeCustomSession(configuration:)` owner-returning API and retain the returned owner; plain `URLSession.shared` bypasses the hardened cookie/session policy. DEBUG proxy trust is not a public app API knob; keep packet-capture delegates in debug-only app/package-internal wiring.
- Token refresh uses `Endpoint<Token>` with `MavioCorePath.refreshToken` and no-refresh/current-token auth to avoid recursive refresh while still authenticating the refresh call. `AppAuthSessionCoordinator.loadRefreshedSession()` loads and stages the refreshed session, and `commitRefreshedSession(_:)` commits only the latest loaded session after the package refresh coordinator accepts it.
- GCS check-range is an `.external(ExternalDestination)` endpoint with an empty `.uploadData` task, `acceptableStatusCodes: .success.adding(308)`, and an endpoint-local `.custom` decoder. The generic pipeline only decides whether the status is acceptable; the decoder owns all GCS `308`/`Range` interpretation, including rejecting malformed or body-bearing `308` responses.
- Gemini direct Google init/upload endpoints use `.external(ExternalDestination)`, so they never receive Mavio default headers or refresh semantics. The Mavio-forwarded Gemini init endpoint uses `.mavio(path:auth:)`.
- Upload timeout profiles such as `.uploadOptimized` and `.largeFileUploadOptimized` are finite foreground transfer profiles. They tune request/resource deadlines and network service hints; they do not provide true background upload semantics such as persisted URLSession tasks, relaunch recovery, or delegate restoration.
- Header-driven Gemini init decoding is explicit: missing `x-goog-upload-url` throws `NetworkError.invalidResponse`; there is no old `nil` fallback.
- `UserCore`, `User`, and `Token` in this green host are placeholder app-side types. Replace them with the real UI/session model and backend DTO before restoring the full product surface.
