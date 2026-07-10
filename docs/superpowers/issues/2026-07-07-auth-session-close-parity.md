# Auth Session Close Parity

Status: complete

## What to build

Align closed auth-session access semantics across iOS and Android by making iOS report cancellation after close, matching Android.

## Acceptance criteria

- [x] iOS `CoordinatedAuthSession.accessToken(policy:)` throws `CancellationError` after close.
- [x] iOS `currentAccessTokenContext()` throws `CancellationError` after close.
- [x] Android's existing `CancellationException` behavior remains unchanged.
- [x] Tests document the shared lifecycle-cancellation contract.

## Verification

- `swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests`

## Blocked by

None - can start immediately.
