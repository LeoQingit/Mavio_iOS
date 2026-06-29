# Network Upload Timeout Profiles Design

> Implemented. Retained as design history; current runtime truth is source/tests plus `docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md`. True background-transfer semantics remain a separate documentation issue: `docs/superpowers/issues/2026-06-29-network-upload-optimized-background-session-docs.md`.

Date: 2026-06-28

## Context

Android now defaults `NetworkSessionConfiguration.callTimeout` to 60 seconds, matching the iOS default `SessionConfiguration.timeoutIntervalForResource`. That closes the previous Android unbounded-call risk, but it also means production uploads on both platforms can hit a 60 second whole-call wall.

The product path includes large media uploads. A 60 second whole-call timeout is too short for large files or weak mobile networks. The fix should keep finite deadlines, avoid returning to unbounded uploads, and keep iOS and Android behavior aligned.

The timeout durations are aligned, but the underlying connectivity behavior remains platform-specific. MavioNetwork's iOS `SessionConfiguration` presets apply `timeoutIntervalForResource` on URLSession configurations with connectivity waiting enabled by default. Android applies OkHttp `callTimeout` and keeps `retryOnConnectionFailure(false)`, so it does not add a URLSession-style connectivity wait layer. Weak-network outcomes may therefore differ even when both platforms use the same 60s, 600s, or 3600s budget.

URL, host, path, baseURL, and port input-defense findings remain intentionally out of scope for this design.

## Decision

Add explicit upload timeout profiles to the upload task options on both platforms:

- `standard`: current default behavior, using the ordinary 60 second session/call timeout.
- `uploadOptimized`: finite upload profile with a 600 second whole-call/resource timeout.
- `largeFileUploadOptimized`: finite large-file upload profile with a 3600 second whole-call/resource timeout.

Production upload endpoints will opt into these profiles explicitly:

- GCS upload range/probe endpoints use `uploadOptimized`.
- Gemini direct data/file upload endpoints use `largeFileUploadOptimized`.

The implementation will not infer profiles from file size or task shape. It will not make every upload use a longer timeout by default.

## Public API

iOS will extend `UploadOptions` with a timeout profile field. The profile maps to existing `SessionConfiguration` presets:

- `.standard` -> existing client session behavior.
- `.uploadOptimized` -> `SessionConfiguration.uploadOptimized`.
- `.largeFileUploadOptimized` -> `SessionConfiguration.largeFileUploadOptimized`.

Android will extend `UploadOptions` with the same profile names. The profile maps to `NetworkSessionConfiguration` values with equivalent call timeout durations:

- `Standard` -> existing session owner/client configuration.
- `UploadOptimized` -> 600 seconds.
- `LargeFileUploadOptimized` -> 3600 seconds.

## Runtime Approach

The upload profile is part of the upload task options. When an endpoint is sent:

1. The pipeline detects the upload profile from `UploadOptions`.
2. `standard` uses the client/session already in use.
3. Non-standard upload profiles execute through a transport/session configured with the profile's longer finite timeout.
4. Upload progress semantics stay unchanged by this design.
5. Retry, replay, redirect, auth, logging, and response body limit semantics stay unchanged.

For iOS, the implementation should reuse existing `SessionConfiguration` presets rather than inventing new duration constants.

For Android, the implementation should add equivalent named configuration helpers and ensure the owned OkHttp client actually applies the selected `callTimeout`.

This design intentionally does not add Android connectivity-wait semantics. The runtime contract is finite, explicit upload budgets with preserved platform-native connection behavior.

## Scope

In scope:

- Add upload timeout profile model/API to both platforms.
- Add transport/session routing needed for profile-specific finite upload timeout.
- Explicitly wire production GCS and Gemini upload endpoints to the selected profiles.
- Add behavior-focused tests using TDD.
- Update local issue/docs notes only where needed to reflect the chosen decision.

Out of scope:

- URL, host, path, baseURL, or upload URL port validation.
- Dynamic timeout selection based on file size.
- Infinite upload timeouts.
- Query encoding runtime policy.
- iOS `NetworkClient.close()`.
- Android app-glue shared-owner close behavior.
- Redirect hop limit parity.
- Coverage threshold gates.
- Android connectivity-wait parity with iOS `waitsForConnectivity`.

## Testing Strategy

Tests should verify behavior through public or package-level interfaces rather than source-string checks.

Required tests:

- iOS: `UploadOptions` defaults to `standard`.
- iOS: GCS range/probe endpoint carries `uploadOptimized`.
- iOS: Gemini direct data/file upload endpoints carry `largeFileUploadOptimized`.
- iOS: a non-standard upload profile results in a session/resource timeout matching the selected preset.
- Android: `UploadOptions.Standard` keeps existing default behavior.
- Android: GCS range/probe endpoint carries `UploadOptimized`.
- Android: Gemini direct data/file upload endpoints carry `LargeFileUploadOptimized`.
- Android: the selected profile produces an OkHttp client `callTimeoutMillis` matching 600s or 3600s.
- Existing upload progress final-timing tests remain green.
- Existing retry/replay safety tests remain green.

## Open Questions Resolved

- Should the 60 second upload wall be fixed? Yes.
- Should the fix use finite or infinite timeouts? Finite.
- Should there be one upload profile or two? Two: 600s and 3600s.
- Should profile selection be explicit or file-size based? Explicit endpoint wiring.
- Should the API be generic per-endpoint timeout or upload-specific? Upload-specific via `UploadOptions`.
- Should all uploads default to long timeouts? No. Only production upload endpoints opt in.

## User Approval

The user approved this design direction in conversation on 2026-06-28:

- Use finite upload profiles.
- Use two profiles: 600s and 3600s.
- Wire profiles explicitly by production endpoint.
- Add the API on `UploadOptions`.
- Only production upload endpoints opt in.
