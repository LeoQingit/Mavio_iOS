# Mavio Backend SDK Adaptation Design

## Context

The backend contract comes from the Scalar/OpenAPI document at `http://testing.api.mavio.ai:9000/scalar`.
The document is OpenAPI 3.1 for `Volobackend` version `0.2.1`.

The current iOS project already has a hardened network package at `Packages/MavioNetwork`.
It provides `Endpoint<Response>`, `NetworkClient`, Mavio path validation, auth retry, response body limits,
logging, and backend error parsing. The App target currently wires environment, device info, token storage,
and refresh behavior around that package.

This work changes `Packages/MavioNetwork` from a transport-only framework into a transport framework plus
Mavio backend SDK. Business endpoint factories and API models move into the package, while the App target
continues to own app state, token persistence, and UI transitions.

## Backend Contract Summary

The relevant backend endpoints are:

- `POST /sessions`: unified authentication by tagged payload variant.
- `GET /sessions`: list active sessions.
- `DELETE /sessions/current`: sign out current session.
- `POST /sessions/current/refresh`: refresh the current session JWT.
- `DELETE /sessions/{id}`: revoke a session.
- `GET /users/me`: fetch current user.
- `PATCH /users/me`: update username.
- `DELETE /users/me`: delete current account.
- `GET /users/me/credits`: list credit changes.
- `PUT /users/me/email`: change email with verification code.
- `POST /users/me/email/bind`: bind email and password for Apple-only users.
- `PUT /users/me/password`: change password.
- `POST /verifications`: request an email verification code.

Authentication uses `Authorization: Bearer <JWT>`. The backend also documents a cookie scheme, but this client
will not use it. `URLRequest.httpShouldHandleCookies = false` remains part of the request contract.

Backend errors use the existing shape:

```json
{
  "code": "Database",
  "detail": {},
  "msg": "internal error, please contact support"
}
```

The existing `BackendError(code:detail:msg:)` model remains the central error representation.

## Decisions

### SDK Ownership

Mavio business API models and endpoint factories live in `Packages/MavioNetwork`.
The package exposes endpoint builders for the backend contract, and app code calls those builders through the
existing `MavioAPIClient.send(_:)` flow.

This intentionally couples the package to Mavio backend paths and models. The tradeoff is accepted because the
chosen direction is an SDK-style package rather than a generic transport-only package.

### Base URL

The App target uses the backend-document host for debug builds:

```text
http://testing.api.mavio.ai:9000
```

Release builds keep the production HTTPS host:

```text
https://api.mavio.ai
```

The earlier assumption that `https://testing.api.mavio.ai` could serve the new sessions contract was wrong:
manual smoke checks showed `/sessions/current/refresh` returns 404 on that host but returns the documented
401 JSON envelope on `http://testing.api.mavio.ai:9000`. Debug builds therefore need a narrowly scoped ATS
exception for `testing.api.mavio.ai`.

### Authentication

The client uses Bearer tokens only.

- Login/register/Apple auth endpoint uses `.none`.
- Refresh endpoint uses `.noRefresh`, because it must send the current token but must not recursively force a refresh.
- Protected API endpoints use `.refreshable`.
- 401 behavior keeps the existing auth retry/failure pipeline.
- Cookies remain disabled.

The old refresh path `/users/me/.refresh-token` is replaced by `/sessions/current/refresh`.

### Token Model

The backend returns:

```json
{
  "token": "...",
  "token_type": "Bearer",
  "expires_at": 1770000000
}
```

The SDK adds `JwtDetail` with `token`, `tokenType`, and `expiresAtUnixSeconds`.
It also exposes `expiresAtDate` as `Date(timeIntervalSince1970:)`. The App target converts `JwtDetail` into
its existing `Token(token:expiresAt:)` model, keeping the package independent from App target types.

The SDK decodes `token_type` and exposes it, but request authorization continues to use the package's existing
Bearer formatting. If the backend changes `token_type`, product code can inspect the model before saving it.

### Time Fields

Only token expiry is converted to `Date`, because refresh logic depends on it.

Other backend view timestamps remain strings in SDK response models:

- `SessionView.createdAt`
- `SessionView.lastSeenAt`
- `UserView.createdAt`
- `UserView.updatedAt`
- `CreditChangeView.createdAt`

This avoids a global date decoding strategy and keeps RFC 3339 formatting differences from breaking unrelated
view model decoding.

### Password Hashing

Network models accept `passwordHash` only. They do not accept plaintext passwords and do not compute SHA-256.

The backend contract requires `password_hash`; UI or domain code is responsible for hashing before building
network requests.

### Tagged Auth Payload

`AuthPayload` encodes the documented externally tagged variants:

```json
{ "EmailPassword": { "email": "...", "password_hash": "..." } }
```

```json
{ "EmailRegister": { "email": "...", "password_hash": "...", "code": "...", "username": "..." } }
```

```json
{ "Apple": { "identity_token": "...", "username": "..." } }
```

`username` is optional for the Apple variant.

### Client Headers

Mavio-owned endpoints strictly send the new documentation headers:

- `X-App-Code`
- `X-App-Version`
- `X-App-Platform`
- `X-App-Platform-Version`
- `X-App-Time`

The old headers are removed and not retained for compatibility:

- `X-App-Id`
- `X-OS-Name`
- `X-OS-Version`
- `X-Device-Model`

`DeviceInfoProviding` changes to expose the new values. The App target's `AppDeviceInfoProvider` maps:

- `appCode`: bundle identifier fallback.
- `appVersion`: `CFBundleShortVersionString` fallback.
- `appPlatform`: device idiom such as `iPhone` or `iPad`, with a safe fallback.
- `appPlatformVersion`: OS version.

`X-App-Time` is generated per request by the request preparer using an RFC 3339 timestamp with time zone.

### Endpoint Organization

Add SDK endpoint factories and models under `Packages/MavioNetwork/Sources/MavioNetwork/`:

- `MavioAuthAPI.swift`
- `MavioUserAPI.swift`
- `MavioVerificationAPI.swift`
- `MavioAPIModels.swift`

The exact file split can be adjusted during implementation if a narrower split keeps files clearer, but the
business API remains inside `Packages/MavioNetwork`.

The App target removes local fixed-path assumptions where possible and uses SDK endpoint factories for refresh
and future business requests.

## API Surface

The SDK should provide endpoint factories equivalent to:

- `MavioAuthAPI.signIn(_ payload: AuthPayload) -> Endpoint<JwtDetail>`
- `MavioAuthAPI.refreshSession() -> Endpoint<JwtDetail>`
- `MavioAuthAPI.signOut() -> Endpoint<EmptyResponse>`
- `MavioAuthAPI.listSessions() -> Endpoint<[SessionView]>`
- `MavioAuthAPI.revokeSession(id: String) -> Endpoint<EmptyResponse>`
- `MavioUserAPI.me() -> Endpoint<UserView>`
- `MavioUserAPI.updateProfile(username: String) -> Endpoint<UserView>`
- `MavioUserAPI.deleteAccount() -> Endpoint<EmptyResponse>`
- `MavioUserAPI.listCredits() -> Endpoint<[CreditChangeView]>`
- `MavioUserAPI.changeEmail(email: String, code: String) -> Endpoint<UserView>`
- `MavioUserAPI.bindEmail(email: String, passwordHash: String, code: String) -> Endpoint<UserView>`
- `MavioUserAPI.changePassword(oldPasswordHash: String, newPasswordHash: String) -> Endpoint<EmptyResponse>`
- `MavioVerificationAPI.requestCode(email: String, purpose: CodePurpose) -> Endpoint<EmptyResponse>`

All endpoint factories use `MavioPath` or `MavioCorePath` and never build raw full URLs.

## Testing

Package tests cover:

- New request models encode snake_case fields correctly.
- `AuthPayload` encodes each externally tagged variant exactly as documented.
- `JwtDetail` decodes `token`, `token_type`, and integer `expires_at`.
- `JwtDetail` converts expiry seconds to `Date`.
- Endpoint factories use documented paths, methods, auth policies, body tasks, and decoders.
- Mavio request preparation sends only the new header names for Mavio endpoints.
- Old header names are absent from prepared Mavio requests.
- Refresh endpoint uses `/sessions/current/refresh` and `.noRefresh`.
- Backend error envelopes still decode through `BackendError`.

App tests cover:

- `AppDeviceInfoProvider` conforms to the new `DeviceInfoProviding` contract.
- `AppAuthSessionCoordinator` loads `JwtDetail` from the SDK refresh endpoint and stores an App `Token`.
- Existing network wiring remains able to build a shared `MavioAPIClient`.

Automated tests do not call the real backend. Optional manual smoke tests may use `curl` or short local commands
to verify endpoint reachability and unauthorized behavior.

## Migration Notes

The current working tree already contains uncommitted changes inside `Packages/MavioNetwork` and an unrelated
untracked plan file. Implementation must build on the current working tree, never reset or overwrite those
changes, and stage only files intentionally modified for this adaptation.

Because `DeviceInfoProviding` is a public package protocol, changing its requirements is a breaking package API
change. This is acceptable for the current app-focused adaptation, but tests must be updated together with
all local conformers and stubs.

## Out of Scope

- OpenAPI code generation.
- Plaintext password hashing in the network layer.
- Cookie-based authentication.
- Backward compatibility for old client header names.
- Real-backend calls in automated tests.
- UI flows for login, registration, profile editing, or verification code entry.
