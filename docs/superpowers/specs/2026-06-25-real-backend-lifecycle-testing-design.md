# Real Backend Lifecycle Testing Design

## Context

The iOS networking stack now targets the testing backend documented at `http://testing.api.mavio.ai:9000/scalar`.
The account APIs live in `Packages/MavioNetwork`, while the app wires those APIs through `AppNetworkEnvironmentProvider`, `NetworkClient.Dependencies`, and `AppAuthSessionCoordinator`.

The next step is to verify the current network architecture against the real testing backend, not only local stubs. The test environment uses a fixed verification code, `037941`.

## Goals

- Exercise a full email-account lifecycle against the real testing backend.
- Make App XCTest the primary verification path so app wiring is covered.
- Add a Swift CLI smoke tool as a fast backend and SDK probe that does not depend on Simulator availability.
- Solve flaky or blocked test execution caused by vague Xcode destinations or unavailable simulators.
- Keep destructive tests opt-in and limited to accounts created by the test run.

## Non-Goals

- Do not run real backend tests by default in normal unit-test workflows.
- Do not test production `https://api.mavio.ai`.
- Do not use real user accounts.
- Do not rely on cookies; tests use Bearer auth.
- Do not automate Apple login in this phase.

## Test Account Strategy

Each run creates a unique disposable account:

- Email: `mavio-e2e-<timestamp>-<short-random>@example.com`
- Initial username: `e2e_<short-random>`
- Updated username: `e2e2_<short-random>`
- Initial password hash: deterministic SHA-256 hex value from a generated test password.
- Updated password hash: deterministic SHA-256 hex value from a different generated test password.

The lifecycle test deletes the account at the end. If a run fails before deletion, the test output must include the generated email, usernames, and last completed step so the account can be cleaned manually.

## Primary Path: Opt-In App XCTest

Create `MavioTests/RealBackendLifecycleTests.swift`.

The test file is skipped unless all required opt-in values are present:

- `MAVIO_REAL_BACKEND_TESTS=1`
- `MAVIO_TEST_VERIFICATION_CODE=037941`
- `MAVIO_TEST_BASE_URL=http://testing.api.mavio.ai:9000` by default, overridable through environment.

The XCTest must exercise App wiring, not only package endpoint construction. It must build clients through the app networking boundary. When a custom base URL is needed, the test may inject a test `NetworkEnvironmentProviding`, but it must still use the app `NetworkClient.Dependencies` shape, app device-info provider behavior, and the real `MavioNetwork` request pipeline.

### XCTest Lifecycle

One end-to-end test must run the full destructive lifecycle in order:

1. Request a register verification code with `MavioVerificationAPI.requestCode`.
2. Register the disposable email account with `MavioAuthAPI.signIn(.emailRegister(...))`.
3. Assert the JWT response has a Bearer token and future expiry.
4. Fetch `/users/me` and assert email, username, password state, and credit balance shape.
5. Refresh the session with `MavioAuthAPI.refreshSession`.
6. Use the refreshed token to fetch `/users/me` again.
7. List sessions and assert at least one current session.
8. List credits and assert the response decodes as an array.
9. Update username through `MavioUserAPI.updateProfile`.
10. Change password through `MavioUserAPI.changePassword`.
11. Assert the previous token no longer authorizes protected user requests, or document the actual backend behavior if the server keeps the current request valid until the next request cycle.
12. Log in with the new password.
13. Delete the account with `MavioUserAPI.deleteAccount`.
14. Assert the deleted account token can no longer fetch `/users/me`.

The test must use `defer` cleanup when a token is available, but cleanup must never delete an externally supplied account. Only generated test-run accounts are eligible for deletion.

## Secondary Path: Swift CLI Smoke Tool

Create `Tools/MavioBackendSmoke` as a standalone SwiftPM executable package that depends on local `Packages/MavioNetwork`.

The CLI runs the same lifecycle as XCTest, using the same default base URL and verification code environment variables:

- `MAVIO_TEST_BASE_URL`
- `MAVIO_TEST_VERIFICATION_CODE`

The CLI exists for fast diagnosis:

- If CLI passes and XCTest fails, the issue is likely App wiring, Simulator, destination, signing, or XCTest environment.
- If CLI fails before XCTest runs, the issue is likely backend availability, SDK request/decoder behavior, auth policy, or test data.

The CLI must print compact structured progress:

```text
[1/14] request register code ... ok
[2/14] register disposable account ... ok user=<id>
...
```

On failure, it prints the failing step, backend `code/msg` when available, and disposable account identifiers.

## Simulator And Destination Runner

Add `Scripts/run-real-backend-tests.sh` to make real XCTest execution repeatable.

The script must:

1. Export the opt-in environment values.
2. Call `xcodebuild -showdestinations -project Mavio.xcodeproj -scheme Mavio`.
3. Prefer a concrete available iPhone simulator destination.
4. If no suitable destination exists, use `xcrun simctl list -j` with a timeout.
5. Create a dedicated simulator such as `Mavio Real Backend iPhone` only when a compatible runtime and device type are available.
6. Boot the simulator before running tests.
7. Run:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination "id=<SIMULATOR_UUID>" \
  -only-testing:MavioTests/RealBackendLifecycleTests
```

The script must timeout Simulator discovery commands instead of hanging indefinitely, and must print actionable diagnostics when it cannot find or create a simulator.

## Error Handling And Assertions

The tests must treat backend envelopes as first-class diagnostics:

- 401 after deletion is expected.
- 429 from `/verifications` means the environment rate limit was hit; print the email and purpose.
- 422/Validation means the client payload no longer matches the contract.
- `InvalidCredentials`, `InvalidVerificationCode`, `EmailTaken`, and `UsernameTaken` must fail with the backend `msg`.

Assertions must verify behavior without overfitting incidental server fields:

- RFC 3339 timestamps must decode as strings unless app code explicitly converts them.
- `JwtDetail.expires_at` must be checked as a future Unix timestamp.
- Session IDs and user IDs must be non-empty UUID-like strings.
- Credits may be an empty array.

## Safety Rules

- Destructive flows are disabled unless `MAVIO_REAL_BACKEND_TESTS=1`.
- Tests generate their own account and must not accept a preexisting real account for deletion.
- The CLI and XCTest must never log raw JWTs by default.
- The old headers must not be reintroduced for real backend tests.
- The Debug HTTP exception remains restricted to `http://testing.api.mavio.ai:9000`.

## Verification Strategy

Implementation is complete only when these commands have fresh evidence:

```sh
swift test --package-path Packages/MavioNetwork
xcodebuild build-for-testing -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
Tools/MavioBackendSmoke/.build/debug/MavioBackendSmoke
Scripts/run-real-backend-tests.sh
```

If a real Simulator run cannot execute on the machine, the result must state the exact failing discovery or `xcodebuild test` command and include CLI smoke output as the backend/SDK control.

## Open Decisions

- None. The current agreed direction is App XCTest first, Swift CLI smoke in parallel, and a dedicated runner script to make Simulator destination selection reliable.
