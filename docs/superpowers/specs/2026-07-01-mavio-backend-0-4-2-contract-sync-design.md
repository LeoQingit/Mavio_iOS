# Mavio Backend 0.4.2 Contract Sync Design

## Context

The backend contract is the Scalar/OpenAPI document at `http://testing.api.mavio.ai:9000/scalar`, authenticated with the provided basic-auth credentials. The document identifies Volobackend version `0.4.2`.

Both clients already have mature Mavio network SDKs:

- iOS: `mavio_ios/Packages/MavioNetwork`
- Android: `mavio_android/mavio-network`

The current SDKs were adapted to an earlier backend contract. Transport behavior, Mavio request preparation, Bearer authentication, refresh handling, cookie isolation, and backend error envelope parsing already match the current document. This work only synchronizes the business API model and endpoint factory surface with the `0.4.2` document.

## Scope

Update the iOS and Android network SDKs, unit tests, and safe real-backend smoke support. Do not implement UI flows, persistence changes, or plaintext password hashing.

The sync covers:

- `CodePurpose.ResetPassword`
- `POST /users/password/reset`
- `GET /users/me/credits/today`
- `POST /users/me/invite/redeem`
- Full optional profile update payload fields from `PATCH /users/me`
- New `UserView` fields for invite and athletic profile state

## Existing Behavior To Keep

Mavio-owned requests continue to:

- Use `Authorization: Bearer <JWT>` for protected endpoints.
- Disable cookies in request preparation.
- Send documented `X-App-*` headers.
- Use `.refreshable` for protected business endpoints.
- Use `.noRefresh` only for `/sessions/current/refresh`.
- Parse backend error envelopes shaped as `{ "code": "...", "detail": ..., "msg": "..." }`.
- Treat 401 through the existing auth retry/unauthorized path.

## API Model Changes

Add shared model concepts on both platforms with idiomatic naming and documented wire keys:

- `ResetPasswordPayload`
  - `email`
  - `code`
  - `new_password_hash`
- `RedeemInvitePayload`
  - `code`
- `HeightInput`
  - `value`
  - `unit`
- `WeightInput`
  - `value`
  - `unit`
- `HeightView`
  - `value`
  - `unit`
- `WeightView`
  - `value`
  - `unit`

Enums:

- `CodePurpose`: `Register`, `ChangeEmail`, `ResetPassword`
- `GenderInput`: `male`, `female`, `undisclosed`
- `DominantHandInput`: `left`, `right`
- `HeightUnitInput`: `cm`, `ft_in`
- `WeightUnitInput`: `kg`, `lb`

`UpdateProfilePayload` becomes a sparse update payload. Every property is optional, and only supplied properties encode into JSON:

- `username`
- `birthday`
- `gender`
- `dominant_hand`
- `height`
- `weight`
- `ntrp`

The SDK does not attempt to represent “clear this field” semantics, because the backend document says profile update does not support clearing fields.

`UserView` gains optional profile fields and required invite fields:

- Required: `invite_code`, `invite_redeemed`
- Optional: `birthday`, `gender`, `dominant_hand`, `height`, `weight`, `ntrp`

Timestamp fields remain strings except `JwtDetail.expiresAtDate`, matching the existing SDK decision.

## Endpoint Changes

iOS adds endpoint factories under `MavioUserAPI`:

- `listCreditsToday() -> Endpoint<[CreditChangeView]>`
- `redeemInvite(code: String) -> Endpoint<UserView>`
- `resetPassword(email: String, code: String, newPasswordHash: String) -> Endpoint<EmptyResponse>`
- `updateProfile(_ payload: UpdateProfilePayload) -> Endpoint<UserView>`

The existing `updateProfile(username:)` convenience remains and delegates to the payload-based overload to preserve current call sites.

Android adds equivalent factories under `MavioUserApi`:

- `listCreditsToday(): Endpoint<List<CreditChangeView>>`
- `redeemInvite(code: String): Endpoint<UserView>`
- `resetPassword(email: String, code: String, newPasswordHash: String): Endpoint<EmptyResponse>`
- `updateProfile(payload: UpdateProfilePayload): Endpoint<UserView>`

The existing `updateProfile(username: String)` convenience remains and delegates to the payload-based overload.

All endpoint factories use existing `MavioCorePath` or validated `MavioPath` values. No full URLs are introduced.

## Paths And Auth Policies

- `GET /users/me/credits/today`: `.refreshable`
- `POST /users/me/invite/redeem`: `.refreshable`
- `POST /users/password/reset`: no auth

Existing paths and auth policies remain unchanged.

## Test Strategy

Use TDD for each platform.

iOS package tests:

- `CodePurpose.resetPassword` encodes as `ResetPassword`.
- `UpdateProfilePayload` encodes only supplied fields and uses documented snake_case keys.
- `UserView` decodes required invite fields and optional profile fields.
- `MavioUserAPI` factories expose the new paths, methods, auth policies, bodies, and decoders.
- Existing username-only update convenience still encodes `{"username":"..."}`.

Android package tests mirror the same contract with Kotlin serialization.

Real-backend smoke support may be extended only where safe:

- The lifecycle tests can continue to assert new `UserView` fields decode during existing `/users/me` calls.
- Do not add automated invite redemption or reset-password lifecycle steps unless the fixture account lifecycle can prove they are safe and repeatable.

## Risks

`UserView` invite fields are required by the `0.4.2` document. Making them non-optional may surface stale fixture JSON in tests. That is acceptable; fixtures should be updated to the documented shape.

`UpdateProfilePayload` optional fields must omit absent values. Encoding `null` for absent fields could accidentally express semantics the backend does not support. Tests must prove omission.

Android Kotlin serialization omits `null` only when the configured `Json` has `explicitNulls = false` or when nullable optional properties are not encoded by defaults. Endpoint preparation currently uses `Json`; implementation must verify actual request bytes and adjust payload or serializer strategy if needed.

## Out Of Scope

- OpenAPI code generation.
- UI screens and ViewModels.
- Plaintext password hashing.
- Cookie auth.
- Automatic real-backend tests for invite redemption or password reset.
- Refactoring the existing transport/auth pipeline.
