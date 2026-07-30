Status: complete

## What to build

Ensure iOS `NetworkClient.close()` prevents every later retry/replay attempt, including transport retry, HTTP status retry, and 401 auth replay paths that were already in progress.

## Acceptance criteria

- [x] Closing during retry sleep prevents the next transport attempt.
- [x] Closing during HTTP status retry sleep prevents the next HTTP attempt.
- [x] Closing during 401 replay prevents the replay attempt.
- [x] Tests exercise behavior through `NetworkClient.send`.

## Verification

- `swift test --package-path Packages/MavioNetwork`

## Blocked by

None - can start immediately.
