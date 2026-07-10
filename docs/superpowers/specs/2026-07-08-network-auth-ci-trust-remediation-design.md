# Network Auth and CI Trust Remediation Design

## Scope

This pass fixes the confirmed findings from the latest multi-agent review that can be resolved in source:

- iOS must report terminal auth refresh failures even when the caller task is already cancelled after the terminal failure is known.
- Android CI validators must fail closed for job-level `continue-on-error`, mutable canonical iOS repository identity, and incomplete fixture sparse checkout.
- Android app auth wiring tests must prove production behavior through runtime state instead of source substrings.
- Android app auth failure coalescing must include every relevant session generation when concurrent failure clears overlap.
- Android refresh-client storage must have the same synchronization intent as iOS.
- iOS required XCTest guards must name the login-required tests that now prove the app-level invalidation behavior.

This pass does not implement URL, host, path, baseURL, or upload-port input-defense changes. The iOS upload non-443 port parity gap remains intentionally deferred with the rest of that class.

## Design

### iOS terminal refresh failure reporting

`AuthRetryHandler` should treat non-cancellation terminal auth failures as session-invalidating side effects. The reporting helper must not skip `authSession.handleRefreshFailureIfNeeded` only because the surrounding request task is cancelled after the failure is already known. Real cancellation failures still do not notify.

The observable contract is:

- refresh cancellation remains `CancellationError` with no auth failure report;
- refresh unauthorized under a cancelled task reports exactly once;
- after reporting, cancellation may still determine the error observed by the cancelled request.

### Android CI trust

Android CI source must be self-contained and fail closed:

- Gradle dependency-verification validator rejects job-level `continue-on-error`;
- Android network workflow uses a fixed canonical iOS repo slug, not `${{ vars.MAVIO_IOS_REPOSITORY }}`;
- sparse checkout includes both `NetworkContractFixtures` and `NetworkContractFixtures.sha256`;
- network CI validator asserts all of the above.

The Android branch protection finding is a human-owned GitHub settings item and remains outside source edits.

### Android app auth runtime proof

Production auth wiring must be proven by behavior. A required app-networking test should instantiate production dependencies, trigger the production coordinator's failure handling, assert `UserCore` becomes login-required, then assert storing a new token clears the state.

The required test list should include this behavior test and the existing `UserCore` login-reset durability test by exact display name.

### Android concurrent failure coalescing

`AppAuthSessionCoordinator.handleRefreshFailure(null)` should always add the computed generation for the current failure to the pending clear set, even when another clear is already pending. This keeps concurrent null-gate failures from losing the later generation.

### Android refresh client storage

`RefreshClientBox` should hide its mutable `NetworkClient?` behind a synchronized or atomic interface. Callers should get/set/clear through methods with a clear happens-before relationship.

## Testing

Use TDD by vertical slice:

- iOS package test first proves cancelled terminal unauthorized refresh still reports.
- Android shell validator tests first prove job-level `continue-on-error`, mutable iOS repo, and missing manifest sparse checkout fail.
- Android app-networking tests first prove production auth wiring and concurrent pending clear generation behavior.
- Existing targeted tests are rerun after each slice.

## Deferred

- GitHub branch protection for `LeoQingit/Mavio_Android/main` remains `ready-for-human`.
- Cross-repo pin fetchability is finalized after commit/push.
- URL/host/path/baseURL/upload-port defense parity remains deferred by user instruction.
