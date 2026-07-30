# Android coordinated refresh load close fence

Status: complete
Priority: P2

## What to build

Align Android's public advanced auth refresh-loading boundary with iOS: a closed `CoordinatedAuthSession` must not start a refresh load, and a close that wins during a load must discard the loaded result exactly once before returning native cancellation.

## Acceptance criteria

- [ ] Close before direct `loadRefreshedSession()` prevents the callback from running and returns `CancellationException`.
- [ ] Close during direct load discards the returned result exactly once and returns `CancellationException`.
- [ ] Ordinary discard failures are suppressed on the primary close cancellation; wrapped or direct JVM fatal errors still escape.
- [ ] Commit and coordinator-owned discard behavior do not double-discard.
- [ ] Focused Android auth tests pass.

## Blocked by

None - can start immediately.

## Resolution

- Added pre-load and post-load close fences to the public advanced refresh-loading boundary.
- A result loaded across close is discarded exactly once in `NonCancellable` context.
- Ordinary discard failure is suppressed on the primary close cancellation; JVM fatal failure still escapes.

## Verification

- Both new regression tests passed.
- Eight adjacent coordinated-session tests passed.
- Independent task review found no issues.
