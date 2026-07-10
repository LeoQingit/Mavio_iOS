# Network Review Remediation Batch 11

Status: ready-for-agent
Owner: Codex
Date: 2026-07-09

## Decisions

- Keep iOS terminal refresh auth failure and cancellation ordering unchanged. Cancellation may win.
- Keep non-replay `.refreshable` first-401 behavior unchanged. First 401 on non-replay endpoints does not perform session repair.
- Keep Gemini memory-backed upload without a hard cap for now. The API remains documented as small-payload, memory-backed usage.

## Fix Scope

1. Android `refreshTokenIfNeeded()` must preserve the primary auth or refresh failure when non-fatal refresh-failure cleanup throws. Cleanup failure should be suppressed onto the primary error. Fatal and cancellation failures still take priority.
2. Repeated auth invalidation when the session is already login-required should be idempotent on both app stores, so stale repeated callbacks do not re-emit login-required side effects.
3. Android `MavioAPIClient.makeTestingClient(...)` must stop being a supported public production API surface.
4. iOS `NetworkClient` should express shared close lifecycle as reference semantics instead of public struct copy semantics.
5. iOS `ProxymanDelegate` must remain DEBUG-only and stop being public package API.
6. Android fixture mirror pin must not be advanced to an uncommitted iOS state. Update only after the iOS commit exists.

## Acceptance

- Add failing tests before behavior changes where practical.
- Run targeted Android and iOS tests for changed areas.
- Run source-shape guards for API-surface changes.
- Document fixture pin sequencing if it remains blocked by commit order.

## Fixture Pin Sequencing

Checked on 2026-07-09:

- iOS HEAD: `ed293cfc28daefa4cb8e793039812f26be1cb2c0`
- Android `.github/network-ci/ios-ref.txt`: `a578261b9536f1b262f8f64cd85ddf151c97ad80`
- iOS and Android worktrees are both dirty.

Do not advance Android's iOS ref pin until the iOS fixture and manifest changes are committed. The next integration step should update the Android pin to that committed iOS SHA and run the Android fixture mirror validation against the committed checkout.

Current Android CI is not mergeable while Android's dirty mirror fixtures remain ahead of the pinned iOS checkout. Resolve by either:

1. Commit the iOS fixture/manifest state first, then update Android `.github/network-ci/ios-ref.txt` to that commit and run the Android CI validator.
2. Revert the Android fixture mirror back to the currently pinned iOS fixtures.

Option 1 preserves the accepted cross-platform contract work. Option 2 makes Android CI green against the old contract but discards the uncommitted fixture mirror update.

## Migration Note

iOS `MavioNetwork.NetworkClient` changes public source shape from `struct` to `final class` to make close lifecycle ownership explicit. This intentionally removes misleading value-copy semantics. Include this in release notes for any external or source-level integrator that may have relied on `let copy = client` looking like an independent value.
