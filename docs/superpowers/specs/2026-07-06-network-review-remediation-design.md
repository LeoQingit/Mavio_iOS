# Network Review Remediation Design

## Context

The July 6 multi-agent review found no Critical issues and one High issue: the real-backend workflow runs Android instrumentation without provisioning an Android AVD on clean GitHub macOS runners. The same review found several Medium issues that are implementable without changing URL/host/path/baseURL input-defense behavior and without making human-owned API decisions.

This remediation intentionally excludes:

- URL, host, path, and baseURL input-defense backlog items.
- iOS auth close/drain ownership, which remains a human/API decision.
- iOS lifecycle error taxonomy changes, which would alter the public error contract.
- GitHub branch protection and secret configuration, which require repository admin action.

## Goals

- Make the real-backend Android instrumentation gate runnable on clean CI runners.
- Prevent device-test skip flags from producing accidental green release evidence.
- Prevent stale Android auth failure cleanup from clearing a newer app session.
- Stabilize the iOS redirect contract fixture gate.
- Preserve upload progress monotonicity across Android replay attempts.
- Move heavy Android upload snapshot file I/O off caller-sensitive coroutine threads.
- Move Android response-body collection off OkHttp callback threads.
- Replace or harden brittle source-string audit gates where behavior tests can cover the same invariant.

## Design

### CI AVD Gate

The real-backend workflow should provision the default AVD before running the synchronized runner. The shell runner remains responsible for starting and cleaning the emulator, but CI must install/create the named AVD so the runner is not dependent on hidden machine state.

The iOS CI config validator should assert that the real-backend workflow provisions the default Android AVD and does not set skip flags for device phases.

### Device Skip Semantics

`MAVIO_SKIP_DEVICE_TESTS=1` remains acceptable for local control-group runs, but it must not be accepted as release evidence. The cross-platform runner should fail closed when an explicit release-gate mode is enabled and a device phase would be skipped. The GitHub real-backend workflow should set that release-gate mode.

### Android Auth Failure Cleanup

`AppAuthSessionCoordinator.handleRefreshFailure()` should bind cleanup to the app session generation observed before the failing request clears session state. If a newer token/session has been committed by the time cleanup executes, cleanup must become stale and must not clear the newer token.

This keeps the existing staging/generation model: refresh commits and failure cleanup both respect `UserCore.sessionGeneration`.

### iOS Redirect Fixture

The redirect fixture protocol should not complete the original 302 after calling `wasRedirectedTo`. The fixture is a parity gate, not a redirect-policy implementation. It should make redirect completion deterministic so same-origin fixture cases consistently assert the final 200 response.

### Android Upload Progress

Upload progress values delivered to the public callback must remain monotonic across retries. A replay attempt must not re-emit `0.0` or any value lower than the highest value already observed by the caller. Terminal `1.0` remains reserved for decode success.

### Android Upload Snapshot I/O

Replay-safe file upload snapshot capture should run on an injected I/O dispatcher. Default production behavior uses `Dispatchers.IO`; tests can inject a single-thread dispatcher to prove the copy does not run on the caller test dispatcher.

### Android Response Body Collection

OkHttp callback `onResponse` should hand off blocking body collection to an injected I/O dispatcher, while preserving exactly-once completion, response/body closing, cancellation propagation, and progress semantics.

### Source Audit Gate Hardening

Existing source-string gates should either be replaced by behavior tests or narrowed to CI config validation where string checks are appropriate. The current priority is to stop relying on dead-code/comment-sensitive checks for runtime invariants.

## Testing

- Add failing tests before implementation for each runtime behavior.
- Run iOS SwiftPM redirect contract tests after fixture changes.
- Run Android focused Gradle tests for app auth, network upload progress, snapshotting, and OkHttp response-body collection.
- Run CI validators after workflow/script changes.
- Finish with read-only multi-agent review across CI, iOS runtime, Android runtime, and parity.

## Acceptance Criteria

- Real-backend workflow provisions the default Android AVD before instrumentation.
- Release-gate mode refuses `MAVIO_SKIP_DEVICE_TESTS=1`.
- Android stale auth failure cleanup cannot clear a newer token/session.
- iOS redirect shared fixture tests pass repeatedly.
- Android replayed upload progress is monotonic.
- Android upload snapshot capture and response body collection run on I/O dispatchers.
- Validators and focused tests pass.
- Multi-agent final review reports no unresolved Critical or High findings.
