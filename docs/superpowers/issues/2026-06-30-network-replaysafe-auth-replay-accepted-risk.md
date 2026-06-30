# Network ReplaySafe Auth Replay Accepted Risk

Status: documented-accepted-risk

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, F2.

Decision: Option C.

## What to build

Document the accepted runtime contract for explicit replay-safe auth replay. The framework will not add a new idempotency-key guard in this slice. Instead, `.replaySafe` remains a caller-owned declaration that the endpoint can safely tolerate body or upload replay after a 401 token refresh.

## Acceptance criteria

- [x] iOS architecture docs state that `.replaySafe` trusts the caller's idempotency declaration.
- [x] iOS architecture docs state that replay-safe body/upload requests may be resent after 401 refresh.
- [x] iOS architecture docs state that the framework does not verify `Idempotency-Key`.
- [x] Android contract docs state the same accepted risk and caller responsibility.
- [x] No runtime replay, URL, host, path, or baseURL validation behavior changes.

## Verification

- Docs-only change; reviewed with `git diff --check`.
- Runtime behavior intentionally unchanged.

## Blocked by

None.
