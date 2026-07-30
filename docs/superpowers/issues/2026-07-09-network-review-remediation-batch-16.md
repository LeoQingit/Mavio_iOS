Status: ready-for-human
Labels: network, parity, ci, test-trust, docs

## What to build

Fix the accepted findings from the latest multi-agent review without changing the explicitly deferred product/security policies.

Out of scope:
- URL/host/path/baseURL input-defense work.
- Gemini memory-backed upload hard cap.
- Production TLS pinning.
- HTTP retained-body policy implementation.
- Transport retry proactive-refresh amplification implementation.

## Acceptance criteria

- [x] Android exposes a high-level app `signOut()` API matching iOS: server sign-out success or already-unauthorized server state clears the matching local session and marks login-required, while preserving newer sessions.
- [x] Android shared fixture loader rejects unknown envelope, case, nested object, and nested object-array fields with the same fail-closed intent as iOS.
- [x] iOS fixture schema validation rejects unknown deeper nested object fields, including upload timeout connectivity metadata.
- [x] `Tools/MavioBackendSmoke` is covered by local and remote CODEOWNERS/branch-protection trust-root validation.
- [x] iOS cross-repo workflows validate Android dependency-verification metadata before running pinned Android Gradle tests.
- [x] Network review docs distinguish targeted-test success from full-validator blockers caused by dirty worktrees or stale cross-repo pins.
- [x] Transport retry proactive-refresh amplification and HTTP retained-body policy have explicit accepted-risk/deferred-policy tracking without implementing those behavior changes.
- [x] Active issue metadata uses canonical triage statuses.

## Blocked by

None - can start immediately.
