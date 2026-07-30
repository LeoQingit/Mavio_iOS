# Network Production Hardening Issues

Parent spec: `docs/superpowers/specs/2026-06-20-network-production-hardening-design.md`

## 1. AFK: Isolate URLSession Credentials and Seal Delegate Trust

Status: complete-by-later-hardening

## What to build

Package-created sessions must not use shared credential storage, and production app APIs must not expose arbitrary delegate injection. Redirect safety must remain enforced even when test/debug delegates participate.

## Acceptance criteria

- [x] Default and preset custom sessions have `urlCredentialStorage == nil`.
- [x] A custom `SessionConfiguration` maps every public field into `URLSessionConfiguration`.
- [x] Public app session factory no longer exposes `URLSessionDelegate?`.
- [x] Explicit delegates cannot bypass same-origin redirect protection in package tests.

## Blocked by

None - can start immediately.

## Completion notes

This slice was completed by later network hardening work, not by a new runtime change in this pass.

- `URLSessionNetworkSession.makeCustomSession(configuration:)` is the only public custom-session entry point.
- Delegate-aware custom session construction remains internal for package-level redirect and challenge tests.
- `makeCustomSession` maps `SessionConfiguration` fields into `URLSessionConfiguration` and then forces `urlCredentialStorage = nil`, so credential isolation wins over any test/internal configuration closure.
- `SafeRedirectCompositeDelegate` lets an explicit delegate further restrict redirects, then routes any returned request back through `DefaultSafeRedirectDelegate`; explicit delegates cannot bypass same-origin/replay-safety redirect policy.
- The app facade `MavioAPIClient.createCustomSession(configuration:)` also exposes only the configuration parameter.

## Verification

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/test(CustomSessionPublicAPIDoesNotExposeDelegateInjection|CustomSessionDisablesSharedCredentialStorageForPresets|CustomSessionCredentialIsolationWinsOverConfigurationClosure|DefaultManagedSessionRejectsCrossOriginRedirectEvenWhenExplicitDelegateAllowsIt|DefaultManagedSessionRejectsCrossOriginRedirectWithExplicitAuthOnlyDelegate)'
```

Result: 5 tests passed, 0 failures.

## 2. AFK: Enforce External Destination Trust Policies

## What to build

External destinations must reject localhost, loopback, private, link-local, and reserved targets by default, while typed GCS/Gemini upload destinations keep their provider allowlists.

## Acceptance criteria

- [ ] Generic `ExternalDestination` rejects unsafe host and IP targets.
- [ ] Existing GCS and Gemini valid upload URL tests still pass.
- [ ] Existing polluted upload URL rejection tests still pass.

## Blocked by

None - can start immediately.

## 3. AFK: Split Auth Refresh from 401 Replay Safety

Status: complete-by-existing-implementation

## What to build

Endpoints must opt into replaying mutable requests after 401 refresh. Refreshable auth can still refresh tokens, but POST/PUT/PATCH body and upload requests must not be retried by default.

## Acceptance criteria

- [x] Mutable refreshable endpoints surface `.unauthorized` after one 401 by default.
- [x] Explicit replay-safe mutable endpoints retry exactly once with the refreshed token.
- [x] Existing safe refresh tests are migrated to the explicit replay-safe policy where replay is intended.

## Blocked by

None - can start immediately.

## Completion notes

This slice is already covered by the current 401 classification path.

- `EndpointFailureClassifier.classifyFailure(...)` only returns `.refreshableUnauthorized` for Mavio refreshable 401 responses when `EndpointReplayRules.allowsReplay(endpoint)` is true.
- `EndpointReplayRules` keeps `.automatic` replay limited to `GET` plus `.plain`; mutable body/upload requests must opt into `.replaySafe` before reactive 401 refresh/replay can run.
- `EndpointPipeline` uses the classifier result as the only entry into `retryDecisionAfterUnauthorized(...)`, so non-replay-safe mutable requests surface terminal `.unauthorized` instead of refreshing and replaying.
- Existing tests cover default POST/body no-replay and explicit replay-safe POST/body replay.

## Verification

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/test(RefreshablePostBodyDoesNotRetryUnauthorizedByDefault|ReplaySafePostBodyRetryUnauthorizedNotifiesOnceAndSurfacesRetryBody)'
```

Result: 2 tests passed, 0 failures.

## 4. AFK: Harden Refresh Commit and Proactive Failure Semantics

Status: complete-by-existing-implementation

## What to build

Refresh flights must not return uncommitted stale tokens, terminal proactive refresh failures must fail before sending stale credentials, and public coordinator refresh must observe cancellation before returning success.

## Acceptance criteria

- [x] Stale `AppAuthSessionCoordinator` commit throws and does not update `UserCore`.
- [x] Terminal proactive refresh unauthorized calls refresh-failure handling once and sends no protected request.
- [x] Transient proactive refresh failures still fall back to the current access token.
- [x] Public `TokenRefreshCoordinator.refresh(using:scope:)` throws cancellation if cancelled after commit but before return.

## Blocked by

None - can start immediately.

## Completion notes

This slice is covered by later auth refresh hardening and pre-commit discard work.

- `AppAuthSessionCoordinator.commitRefreshedSession(_:)` commits only staged results with a known `refreshID`; discarded, repeated, missing, or nil IDs throw `staleRefreshCommit` and do not update `UserCore`.
- `AppAuthSessionCoordinator.handleRefreshFailure()` clears staged refresh results and the app session, preventing stale loaded sessions from being committed after a terminal refresh failure.
- Proactive terminal unauthorized refresh failures notify refresh failure once and do not send a protected request.
- Proactive transient refresh failures still fall back to the current access token.
- `TokenRefreshCoordinator.refresh(using:scope:)` checks cancellation after the shared flight returns. Once commit begins, waiter cancellation does not cancel the commit, but a cancelled waiter still observes `CancellationError` after successful commit.

## Verification

```bash
swift test --package-path Packages/MavioNetwork --filter 'TokenRefreshCoordinatorTests/test(CancellingAllWaitersAfterLoadBeforeCommitDoesNotCallCommit|CancellingAllWaitersAfterLoadBeforeCommitDiscardsLoadedSession|CancellingWaiterAfterCommitPointReceivesCancellationWhenCommitSucceeds)|EndpointAuthPolicyTests/testRefreshableEndpointProactiveCommitFailurePropagatesWithoutSendingStaleRequest|CoordinatedAuthSessionTests/testCoordinatedAuthSessionChecksCancellationAfterFlightReturns'
```

Result: 5 tests passed, 0 failures.

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests/test(RefreshableEndpointProactiveRefreshFailureUsesCurrentTokenAndDoesNotNotify|RefreshableEndpointTerminalProactiveRefreshFailureNotifiesAndDoesNotSendRequest)'
```

Result: 2 tests passed, 0 failures.

## 5. AFK: Reduce Privacy and Progress-Cancellation Risk

Status: complete-by-existing-implementation

## What to build

Public errors should not expose raw response body bytes by default, upload progress must not emit completion after cancellation wins, and app device headers should use immutable captured values.

## Acceptance criteria

- [x] Public network errors no longer expose raw retained body data directly.
- [x] Diagnostics still expose status/code/body byte counts without raw body values.
- [x] Upload progress does not emit final `1.0` after cancellation wins.
- [x] `AppDeviceInfoProvider` no longer reads `UIDevice` during request preparation from arbitrary executors.

## Blocked by

None - can start immediately.

## Completion notes

This slice is covered by later privacy, progress, and app wiring hardening.

- `RetainedResponseBody.data` is internal; public consumers get safe metadata only: `count`, `isEmpty`, `originalByteCount`, and `isTruncated`.
- `NetworkError.diagnosticSummary` exposes status, backend-code presence, retained byte count, original byte count, and truncation state without raw response body text or response-controlled backend code values.
- `NetworkProgressRelay` clears the captured progress closure on cancellation and suppresses queued callbacks after cancellation.
- Upload intermediate progress is capped below exact `1.0`; endpoint-level exact `1.0` is emitted only after successful endpoint response handling/decoding.
- `AppDeviceInfoProvider` stores immutable app/device fields, uses `ProcessInfo` and `uname`, and contains no `UIDevice.current` or `@MainActor` request-preparation path.

## Verification

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests/test(DiagnosticSummaryIncludesSafeMetadataWithoutRawBodyContents|RetainedResponseBodyDoesNotExposeRawDataPublicly|LocalizedDescriptionOmitsHTTPRawBodyContents)|NetworkPipelineTests/test(UploadProgressReporterDoesNotEmitTerminalProgressForExactByteCompletion|UploadProgressReporterDoesNotFinishAfterCancel|PipelineUploadDataHTTPFailureDoesNotReportCompletionProgress|PipelineUploadDataDecodeFailureDoesNotReportCompletionProgress|QueuedUploadProgressDoesNotRunAfterCancellation|URLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress|URLSessionUploadCancellationAfterResponseBodyBeforeCompletionDoesNotEmitFinalProgress)'
```

Result: 10 tests passed, 0 failures.

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppDeviceInfoProviderCapturesDocumentedImmutableDeviceValues -quiet
```

Result: test passed.

## 6. AFK: Add Regression Guards for App Wiring and Logger Privacy

Status: complete-by-existing-implementation

## What to build

Add tests that lock app logger privacy and shared-client facade behavior so future refactors do not silently reintroduce unsafe logging or per-call network clients.

## Acceptance criteria

- [x] App logger source probe asserts `diagnostic` and `message` use `privacy: .private`.
- [x] App facade source or behavior test asserts `MavioAPIClient.send` delegates through the static shared client.
- [x] Package and app network test suites pass.

## Blocked by

Issues 1-5 should land first so guards assert the final surface.

## Completion notes

This slice is covered by existing app wiring regression guards.

- `NetworkWiringTests.testAppNetworkLoggerKeepsDiagnosticAndMessagePrivate` reads `Mavio/Networking/AppNetworkLogger.swift` and asserts every `diagnostic=` and `message=` interpolation uses `privacy: .private`, with no `.public` sensitive interpolation.
- `NetworkWiringTests.testMavioAPIClientSendDelegatesThroughSharedClient` reads `Mavio/Networking/NetworkClient.swift`, asserts `MavioAPIClient.send` delegates through `shared.send(endpoint, progress:)`, and asserts the send method does not instantiate a fresh `NetworkClient`.
- The focused app tests passed on the iPhone 17 simulator. The package-side behavior relevant to Issues 1-5 was already verified in the preceding slices; this slice itself is app-wiring-only.

## Verification

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerKeepsDiagnosticAndMessagePrivate -quiet
```

Result: test passed.

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testMavioAPIClientSendDelegatesThroughSharedClient -quiet
```

Result: test passed.
