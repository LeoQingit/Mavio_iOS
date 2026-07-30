# Android P1 CI/Auth/Progress Hardening Design

## Scope

This batch closes the highest-priority findings from the latest multi-agent review:

- Android refresh-client failure must preserve the refresh-flight session generation gate so an old refresh failure cannot clear a newer login.
- Android CI validator steps must not be bypassable through shell startup environment such as `BASH_ENV`.
- Android upload progress callbacks must continue to treat progress as best-effort for ordinary callback failures, while still letting wrapped fatal JVM errors and wrapped cancellation escape.

Deferred findings remain out of this batch: Retry-After policy, replay snapshot privacy retention, coverage breadth, SwiftUI rendering assertions, backend long-field parity, Android login state observable stream, TLS pinning, redirect hop-count, and upload replay fixtures.

## Design

### Refresh Failure Generation

`MavioAPIClient.CurrentTokenAuthSession` should implement `AuthSessionRefreshFailureContextHandler`. When the refresh client reports failure with a `TokenRefreshFailureReportGate`, the shim forwards that gate to `AppAuthSessionCoordinator.handleRefreshFailure(failureReportGate)`. The no-arg fallback remains for callers that do not have a gate.

The regression test should exercise the production refresh-client factory path: trigger a refresh failure, mutate `UserCore` to a newer token before cleanup, then verify the newer token remains and login-required remains false.

### CI Validator Self-Bypass

All Android validator steps that execute repository scripts in `.github/workflows/network-unit.yml` should use the same hardened shell already used for the unit job validator steps. The validators should also reject unsafe `env` keys on validator steps, especially `BASH_ENV`, `ENV`, `GITHUB_ENV`, `GITHUB_PATH`, `RUBYOPT`, `JAVA_TOOL_OPTIONS`, and `GRADLE_OPTS`.

`validate-network-ci-config.sh` should require lint-job wrapper validation before validators and lock the hardened shell for validator and wrapper steps. `validate-gradle-dependency-verification.sh` should fail closed if any workflow step defines forbidden shell startup or tool-option environment.

The script's own Gradle probes should use explicit `--dependency-verification strict`.

### Upload Progress Fatal/Cancellation

Best-effort progress means ordinary callback exceptions are swallowed. It does not mean fatal JVM errors or cancellation wrapped in framework errors are swallowed.

`EndpointPipeline.emitUploadCompletionIfNeeded()` and `UploadProgressRequestBody.UploadProgressReporter.emit()` should inspect callback exceptions with existing recursive helpers:

- `fatalErrorOrNull()` escapes immediately.
- `networkCancellationExceptionOrNull()` escapes as cancellation.
- other exceptions remain swallowed.

Tests should cover terminal pipeline progress and real upload request body progress for wrapped fatal and wrapped cancellation.

## Verification

Run targeted tests first, then the Android network/app regression set:

- `:mavio-app-networking:test` targeted auth generation test.
- `:mavio-network:test` targeted upload progress tests.
- Android CI validator shell tests.
- `:mavio-network:test :mavio-app-networking:test :mavio-app-networking:requiredAppNetworkingTests`.
- Android validator scripts and `git diff --check`.
