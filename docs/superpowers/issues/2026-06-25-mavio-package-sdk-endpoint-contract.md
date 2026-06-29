Status: closed

# Mavio Package SDK Endpoint Contract

## What to build

Add the Volobackend business contract to `Packages/MavioNetwork` as SDK-style models and endpoint factories. The slice is complete when sessions, users, and verifications can be represented as typed `Endpoint<Response>` values with documented request bodies, response models, paths, methods, and auth policies.

## Acceptance criteria

- [x] SDK models decode and encode the documented backend shapes, including `JwtDetail`, `AuthPayload`, user/session/credit views, and verification purpose.
- [x] Session endpoint factories cover sign in, list sessions, sign out, refresh session, and revoke session.
- [x] User endpoint factories cover current user, profile update, delete account, credits, email change, email binding, and password change.
- [x] Verification endpoint factory covers requesting an email code.
- [x] Package tests prove endpoint paths, methods, auth policies, request bodies, and response decoders match the Scalar/OpenAPI contract.

## Blocked by

None - can start immediately

## Resolution

Closed after verification and one focused test coverage addition.

Evidence:

- `MavioAPIModels.swift` defines `JwtDetail`, `AuthPayload`, request payloads, `CodePurpose`, `SessionView`, `UserView`, and `CreditChangeView` using the documented JSON shapes.
- `MavioAuthAPI.swift` covers sign in, list sessions, sign out, refresh session, and revoke session.
- `MavioUserAPI.swift` covers current user, profile update, delete account, credits, email change, email binding, and password change.
- `MavioVerificationAPI.swift` covers requesting an email verification code.
- `MavioBackendAPITests` verifies model encoding/decoding, endpoint paths, methods, auth policies, request bodies, JSON response decoders, and empty response decoders.

Changes:

- Added explicit coverage that `CodePurpose.changeEmail` encodes as `ChangeEmail`.

Verification:

```sh
swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests
```

Result: 12 tests executed, 0 failures.
