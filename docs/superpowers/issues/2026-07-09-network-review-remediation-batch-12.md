Status: ready-for-agent

## What to build

Remediate the latest dual-platform network review batch without changing the two accepted auth policies:

- iOS terminal auth failure plus cancellation remains cancellation-winning.
- Non-replay `.refreshable` first 401 does not perform session repair.

This batch covers CI trust-root hardening, iOS upload snapshot lifecycle safety, Android terminal 401 invalidation ordering, Android invalidation handler cancellation behavior, and JVM ABI hiding for testing-only app networking hooks.

## Acceptance criteria

- [ ] iOS and Android CODEOWNERS/validators protect all network CI trust-root files touched by fixture parity and submodule checkout behavior.
- [ ] CI validators parse workflow Gradle commands structurally enough that comments or unrelated strings cannot satisfy required `:mavio-app-networking:check` assertions.
- [ ] iOS replay-safe upload snapshots cannot be removed by stale cleanup while active in the current process.
- [ ] iOS cancellation before auth failure reporting wins and does not clear session or mark login-required.
- [ ] Android terminal/replayed 401 auth invalidation happens before response-body-limit enforcement, and cleanup failures are preserved as suppressed errors where applicable.
- [ ] Android session invalidation app callback cannot hang the non-cancellable session cleanup path.
- [ ] Android testing-only app networking factories/hooks are not visible to Java consumers of the production artifact.
- [ ] Targeted tests prove each changed behavior.

## Blocked by

None - can start immediately.
