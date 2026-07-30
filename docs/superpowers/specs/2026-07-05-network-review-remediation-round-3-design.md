# Network Review Remediation Round 3 Design

Status: approved by immediate execution request

## Context

The July 5 multi-agent review found one behavior parity bug and four cleanup/test-quality issues. This remediation stays inside network runtime behavior and test governance. It does not implement URL, host, path, or baseURL input-defense changes.

## Goals

- Align iOS 401 replay retry budgeting with Android: HTTP status retry, 401 replay, and transient transport retry share the same bounded three-attempt budget.
- Prevent stale refreshed tokens from being committed after auth cleanup on both iOS and Android app auth coordinators.
- Replace Android upload replay guard source-string coverage with behavior coverage for non-replay upload files.
- Reduce Android close/drain race test flakiness by bounding waits and avoiding unbounded drain hangs.
- Reconcile the Gradle dependency verification issue status with the current implemented CI state.

## Non-Goals

- No public API changes.
- No new retry policy knobs.
- No URL/host/path/baseURL validation changes.
- No TLS pinning implementation.
- No change to documented intentional platform differences.

## Design

### iOS Retry Budget Parity

iOS currently restarts `transportAttempt` at `1` after a successful 401 auth replay. Android carries the budget forward with `transportAttempt + 1`. iOS will adopt the Android behavior so a sequence such as `503 -> 401 -> transient failure` remains bounded by the same three total retry attempts. Existing tests will be updated test-first to expect the Android observable behavior: fewer requests, fewer sleeps, and terminal failure after the shared budget is exhausted.

### Auth Cleanup Generation Guard

Both app auth coordinators have the same race shape:

1. A refresh result is staged.
2. `commitRefreshedSession` removes the staged token.
3. The coordinator awaits or releases its lock before writing to `UserCore`.
4. `handleRefreshFailure` clears staged sessions and user state.
5. The in-flight commit writes the old refreshed token back.

Both platforms will add an internal generation counter. Staging records the current generation with the staged token. Cleanup increments the generation before clearing user state. Commit removes a staged entry and then re-checks the generation immediately before writing the token. If cleanup has advanced the generation, commit fails as stale and does not write.

The guard remains internal and preserves existing stale-commit error types. Login/register seed hooks are not part of refresh staging and are unchanged.

### Android Test Quality

The close/drain race tests will keep their behavior coverage but add bounded coroutine waits so a deadlock fails deterministically instead of hanging. Existing latches may remain where needed to bridge executor threads, but final waits must be bounded and explicit.

The upload replay guard source audit will be replaced or supplemented by behavior coverage. A non-replay `UploadFile` request should send the original caller path to transport and must not use a private snapshot path.

### Tracker Cleanup

The Gradle dependency verification issue now describes an implemented state: strict CI verification and verification metadata exist in the Android builds. Mark the issue complete and record the verification commands. This is metadata only.

## Testing Strategy

- TDD for each behavior bug: write focused failing tests first, verify RED, then implement minimal code.
- iOS focused SwiftPM tests for retry budget and auth coordinator refresh cleanup.
- iOS focused XCTest if app wiring tests are touched.
- Android focused Gradle tests for app auth coordinator and network pipeline upload behavior.
- CI validator checks and `git diff --check`.
- Multi-agent review after implementation.

## Risk

- The iOS retry budget change may alter a previously more-forgiving retry path. This is intentional parity with Android and the documented shared budget.
- The auth generation guard changes concurrent refresh cleanup semantics. Existing successful commit paths should remain unchanged; only commits racing after cleanup become stale.
