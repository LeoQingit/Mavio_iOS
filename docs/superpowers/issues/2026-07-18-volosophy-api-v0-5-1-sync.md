# Volosophy API v0.5.1 dual-platform sync

Status: complete

## Problem

The production and testing backends are now available at:

- Production: `https://api.volosophy.ai`
- Testing: `https://testing.api.volosophy.ai`

Both authenticated Scalar documents expose the same OpenAPI `0.5.1` contract. The iOS and Android clients still use the retired `mavio.ai` hosts, expose the removed `/users/me/credits/today` endpoint, and do not yet model avatar upload or credit notice APIs.

## Accepted behavior

- Release/production profiles use `https://api.volosophy.ai`.
- Debug/testing profiles use `https://testing.api.volosophy.ai`.
- Remove the obsolete `listCreditsToday` API and its real-backend probes.
- Add optional `last` and `limit` query parameters to credit history.
- Add raw-byte avatar upload returning `UserView`.
- Add nullable credit notice lookup and mark-read reporting.
- Add nullable `avatar` to `UserView`.
- Keep iOS and Android endpoint methods, payload shapes, auth policies, replay policies, and tests semantically aligned.
- Never persist Scalar Basic Auth credentials in the repositories or test output.

## Source contract

- OpenAPI version: `0.5.1`
- Production and testing document SHA-256 after canonical JSON serialization: `89ff6097296bcd9b548871e669d09f9be599781b21bb6c313df1cf25c47505d7`

## Acceptance

- Focused iOS and Android API tests pass.
- Environment configuration tests assert the new hosts.
- Real-backend lifecycle code contains no call to `/users/me/credits/today`.
- Production sources contain no retired `api.mavio.ai` configuration.
- Existing unrelated modified documentation remains untouched.
