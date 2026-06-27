# Android Network Strict Review Remediation Design

## Context

The Android network framework was reviewed by five focused agents across concurrency/lifecycle, security/privacy, HTTP correctness, architecture/maintainability, and iOS parity. The current Android network test gate is red and several runtime semantics differ from the intended iOS-aligned model.

The affected Android repositories are:

- `/Users/leoqin/Developer/Mavio/mavio_android`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking`

The iOS reference remains:

- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`
- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking`
- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests`

## Goals

- Restore the Android network test gate.
- Align Android runtime behavior with the accepted iOS semantics where the review found real drift.
- Fix concrete lifecycle/resource bugs without changing previously accepted API ownership decisions.
- Keep `mavio-network` as the core policy/transport boundary and prevent app glue from depending on OkHttp in production.
- Preserve the user-approved non-goals and avoid re-opening URL/host/path/port input-defense debates.

## Non-Goals

- Do not change `TokenRefreshCoordinator.close()` drain semantics. The current behavior that drains commit-started refreshes is accepted even though a stuck commit can block close.
- Do not make Android strip `x-api-key`, `api-key`, or `x-goog-api-key` from Mavio caller headers unless iOS is changed first. iOS currently keeps these headers on Mavio destinations while treating them as sensitive for logging/cache decisions.
- Do not change `NetworkError.DecodingFailed` to hide its underlying parser error on Android only. If this is hardened, it should be designed as a cross-platform error-surface change.
- Do not make Android `MavioAPIClient.shared` usable without explicit `configureShared(...)`. The pure JVM app-networking package should not invent synthetic device metadata or pull in Android runtime APIs.
- Do not change custom `authSession` close ownership in this batch.
- Do not handle upload URL explicit port validation or other URL/host/path/baseURL caller-input hardening items in this batch.

## Decisions

### 1. Contract Fixtures And Redirect Body Semantics

Android must pass the shared contract fixture tests against the real sibling iOS fixture files.

`ContractFixtureLoaderTest` should assert fixture presence, version, and expected non-empty case counts instead of asserting every fixture has zero cases. This keeps the shared fixtures meaningful and prevents tests from accidentally incentivizing empty contract files.

`RedirectPolicyContractFixtureTest` should continue driving Android transport behavior from `NetworkContractFixtures/redirect-policy.json`. For redirect responses that Android intentionally does not follow, the transport should return the redirect status and headers with an empty retained body. This matches the accepted shared fixture and iOS URLSession behavior more closely than preserving the redirect response body.

### 2. Timeout And Cancellation Classification

Android must distinguish caller/transport-close cancellation from OkHttp timeout failures.

Timeouts configured through `NetworkSessionConfiguration` are network failures, not user cancellation. Replay-safe `GET`/plain requests should continue to use the existing transport retry policy when a call timeout occurs. The transport must not map an OkHttp timeout to `CancellationException` merely because `Call.isCanceled()` returns true.

Android also needs an internal `Throwable.isNetworkCancellation()` equivalent to iOS `Error.isNetworkCancellation`. It should recursively classify cancellation through `NetworkError.RequestFailed` and `NetworkError.DecodingFailed` while keeping timeout failures out of the cancellation bucket.

This classifier should be used in refresh loading and pipeline failure handling so wrapped cancellation stops retries and does not fall back to stale-token refresh behavior.

### 3. Close And Lifecycle Resource Hygiene

`NetworkClient.close()` must be best-effort across owned resources. If closing the owned transport throws, the auth session still must be closed. If both fail, the first failure should be thrown and subsequent failures should be attached as suppressed exceptions.

`AppAuthSessionCoordinator` should reject direct/internal `loadRefreshedSession()` and `commitRefreshedSession(...)` calls after close. Normal public access already flows through `CoordinatedAuthSession`, but direct calls after close should not stage or commit tokens.

The production refresh client box in `MavioAPIClient` should clear its retained `NetworkClient` reference in a `finally` after attempting to close it. This reduces closed-object retention without changing runtime behavior.

### 4. Debug Environment Parity

Android app glue should match iOS environment defaults:

- debug profile: `http://testing.api.mavio.ai:9000`, `isDebug = true`
- release/default production profile: `https://api.mavio.ai`, `isDebug = false`

Because `mavio-app-networking` is a pure JVM package, the implementation should use the smallest reliable Gradle/profile mechanism available in the current project. The design intent is semantic parity with iOS debug/release behavior, not adding Android runtime dependencies to the package.

`MavioAPIClient.shared` should still require explicit configuration with a real `DeviceInfoProvider`.

### 5. App Glue Dependency Boundary

`mavio-app-networking` production code must not depend on OkHttp directly. OkHttp remains hidden behind `mavio-network` transport types. The app module may keep MockWebServer as a test dependency.

Add a source audit test that scans `mavio-app-networking/src/main/kotlin` and fails if production app glue imports `okhttp3`.

### 6. App Glue Tests Use Public APIs

`MavioAPIClientTest` should stop using reflection to instantiate core internal transport types and internal `NetworkClient` constructors. Tests should use public construction paths and MockWebServer where network behavior matters.

The purpose is to keep app glue tests focused on observable behavior and prevent internal core reshaping from breaking tests without a behavior regression.

## Testing Strategy

Use TDD for each vertical slice:

- Write one failing test for the specific behavior.
- Verify the expected failure.
- Implement the minimal change.
- Verify the focused test passes.
- Run the relevant module tests.

Required final verification:

- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test`
- Focused tests for redirect fixture parity, timeout retry, wrapped cancellation, close failure suppression, debug environment profile, dependency/source audit, and app glue public-API tests.
- Git whitespace checks for Android root and `mavio-network`.

## Implementation Slices

1. Contract fixtures and redirect response body parity.
2. Timeout and wrapped cancellation classification.
3. Close and lifecycle resource hygiene.
4. Debug environment parity.
5. App glue dependency boundary and public-API test cleanup.
6. Final integration verification and issue cleanup.

Each slice should be independently reviewable and committed before moving to the next.

## Risks

- Redirect body emptying changes observable behavior for non-followed redirect responses. This is intentional because the shared contract and iOS behavior treat non-followed redirect bodies as empty.
- Debug environment parity may require a small Gradle-generated constant or profile provider in a pure JVM package. The implementation must avoid pulling Android SDK dependencies into `mavio-app-networking`.
- Rewriting reflection-heavy app tests may touch more test code than production code. The rewrite should preserve behavior coverage rather than mirror old test internals.
