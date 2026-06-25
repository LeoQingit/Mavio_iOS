Status: ready-for-agent

# Mavio Package SDK Endpoint Contract

## What to build

Add the Volobackend business contract to `Packages/MavioNetwork` as SDK-style models and endpoint factories. The slice is complete when sessions, users, and verifications can be represented as typed `Endpoint<Response>` values with documented request bodies, response models, paths, methods, and auth policies.

## Acceptance criteria

- [ ] SDK models decode and encode the documented backend shapes, including `JwtDetail`, `AuthPayload`, user/session/credit views, and verification purpose.
- [ ] Session endpoint factories cover sign in, list sessions, sign out, refresh session, and revoke session.
- [ ] User endpoint factories cover current user, profile update, delete account, credits, email change, email binding, and password change.
- [ ] Verification endpoint factory covers requesting an email code.
- [ ] Package tests prove endpoint paths, methods, auth policies, request bodies, and response decoders match the Scalar/OpenAPI contract.

## Blocked by

None - can start immediately
