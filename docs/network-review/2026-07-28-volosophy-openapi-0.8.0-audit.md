# Volobackend OpenAPI 0.8.0 read-only audit

Source: authenticated official Scalar document at `https://api.volosophy.ai/scalar`,
retrieved 2026-07-28. The extracted OpenAPI JSON is
`/tmp/volosophy_openapi_0.8.0.json` (SHA-256
`ddcf7f354567b9aacfa7be6290054c20a8aeab22a75e7b4885247d5a86c2bf5e`).
Baseline: `/tmp/volosophy_openapi_0.7.2.json` (SHA-256
`4a6c84a39ff88bbb261bf367283a7d73b96eefdcfe27f29d7ae5c6810a7fb1ee`).

## Version delta

- Version: `0.7.2` -> `0.8.0` (`#/info/version`).
- Added paths:
  - `POST /emails/availability`
  - `GET /usernames/availability`
  - `POST /users/password/reset/check`
- Added schemas:
  - `EmailAvailabilityPayload`
  - `ResetCodeCheckPayload`
- Removed paths/schemas: none.

## Reset-code check

Source pointer: `#/paths/~1users~1password~1reset~1check/post`.

- Method/path: `POST /users/password/reset/check`
- `operationId`: `check_reset_code`
- Auth: none. The operation has no `security` property and the root document has
  no default `security`.
- Required JSON body:
  `#/components/schemas/ResetCodeCheckPayload`
  - `email`: required string
  - `code`: required string
- Responses:
  - `200`, empty body: verification code is valid.
  - `400`: `InvalidVerificationCode`; invalid, expired, or failure budget
    exhausted.
  - `422`: `Validation`; invalid email, code not six digits, missing field,
    invalid JSON, or missing Content-Type.

Normative behavioral notes in the operation description:

- A successful check does not consume the code and can be repeated.
- Each wrong explicit check consumes one attempt from a shared failure budget
  (default five) used by both check and final reset.
- Do not call automatically when six digits have been entered. Call only on
  explicit user submission.
- Requesting another code does not reset the failure budget. Recovery requires
  the old code to expire before requesting a new one.
- Final `POST /users/password/reset` must reuse the same code.
- A successful check does not guarantee final reset will succeed because the
  code may expire or be concurrently consumed. A final reset `400` must return
  the UI to the code step.

The final reset contract remains
`ResetPasswordPayload { email, code, new_password_hash }`. OpenAPI 0.8.0 adds a
documented `422` response and expands `400` to include exhausted failure budget
(`#/paths/~1users~1password~1reset/post`).

All errors follow the document-level `{ code, detail, msg }` structure described
at `#/info/description`.

## Other new endpoints

### Email availability

Source pointer: `#/paths/~1emails~1availability/post`.

- `POST /emails/availability`
- `operationId`: `email_availability`
- Auth: none
- Required JSON body:
  `#/components/schemas/EmailAvailabilityPayload`, containing required string
  `email`.
- `200` empty: available; `409` `EmailTaken`; `422` `Validation`.
- The operation is read-only. The spec recommends checking before requesting a
  registration code, on blur or with debounce rather than per keystroke.
- The result is subject to TOCTOU; registration may still return `409`.

### Username availability

Source pointer: `#/paths/~1usernames~1availability/get`.

- `GET /usernames/availability`
- `operationId`: `username_availability`
- Auth: bearer or cookie
- Required query string `username` (4-16 characters).
- `200` empty: available; `409` `UsernameTaken`; `422` `Validation`.
- The user's current username also returns `409`.
- The operation recommends debounce and remains subject to TOCTOU.

## SDK gaps

Both SDKs currently lack all three new endpoint factories and path constants.
Both also lack `ResetCodeCheckPayload` and `EmailAvailabilityPayload`.

iOS:

- `Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift`
- `Packages/MavioNetwork/Sources/MavioNetwork/MavioAPIModels.swift`
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`

Android:

- `mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioUserApi.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/mavio/MavioApiModels.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkDestination.kt`

OpenAPI 0.8.0 also removes `username` from the `EmailRegister` payload and
documents Apple auth as only `identity_token`
(`#/components/schemas/AuthPayload`). Both SDK public models still retain an
optional username in these variants. Omitted/null usage remains wire-compatible,
but the public SDK surfaces do not exactly match 0.8.0.

### Username-removal compatibility

The shipping app paths already omit the field:

- iOS `AuthenticationFlowModel` passes a never-populated
  `registrationUsername` (therefore `nil`) to email registration and explicitly
  passes `nil` to Apple auth.
- Android `LaunchSessionCoordinator` explicitly creates
  `AppRegistrationRequest(username = null)`, and no production Android Apple
  constructor exists.

Removing the field therefore does not change current user-visible registration
behavior, but changing the public SDK constructors/cases is source-breaking.
Direct and pattern-matching call sites must be updated.

The non-mechanical exception is real-backend test support. iOS backend smoke
tools and lifecycle tests, and Android `mavio-real-backend-test-support`, still
submit a desired username and later assert that the server returned it. Under
0.8.0 they must capture the server-generated identity from the first
`GET /users/me`. Cleanup guards should use the captured user id (or captured
username as a secondary check) rather than weakening deletion safety.

The smallest exact-contract migration is to remove the obsolete SDK fields and
the app-level dead registration-username state in one pass, update exact JSON
tests to assert that no username is encoded, and update real-backend harnesses
to use the server-generated identity. Retaining an accepted-but-ignored
username compatibility parameter is not recommended because it misrepresents
the server contract.
